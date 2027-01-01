use anyhow::{anyhow, Context, Result};
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use base64::Engine;
use chacha20poly1305::aead::{Aead, KeyInit, Payload};
use chacha20poly1305::{ChaCha20Poly1305, Nonce};
use ed25519_dalek::{Signature, Signer, SigningKey, Verifier, VerifyingKey};
use rand::rngs::OsRng;
use rand::RngCore;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use x25519_dalek::{EphemeralSecret, PublicKey as X25519PublicKey, StaticSecret as X25519Secret};

use crate::config::HostState;

/// Persistent host cryptographic identity matching client Dart implementation.
#[derive(Clone)]
pub struct HostIdentity {
    ed_signing: SigningKey,
    x_secret: [u8; 32],
}

impl HostIdentity {
    pub fn from_state(state: &HostState) -> Result<Self> {
        let ed_seed = decode_32(&state.ed25519_seed, "ed25519_seed")?;
        let x_secret = decode_32(&state.x25519_secret, "x25519_secret")?;
        Ok(Self {
            ed_signing: SigningKey::from_bytes(&ed_seed),
            x_secret,
        })
    }

    pub fn x25519_pub_b64(&self) -> String {
        let secret = X25519Secret::from(self.x_secret);
        let public = X25519PublicKey::from(&secret);
        URL_SAFE_NO_PAD.encode(public.as_bytes())
    }

    pub fn ed25519_pub_b64(&self) -> String {
        URL_SAFE_NO_PAD.encode(self.ed_signing.verifying_key().to_bytes())
    }

    pub fn sign_b64(&self, message: &[u8]) -> String {
        let sig = self.ed_signing.sign(message);
        URL_SAFE_NO_PAD.encode(sig.to_bytes())
    }

    /// Decrypt an E2E envelope encrypted to our static X25519 public key.
    pub fn open_envelope(&self, env: &EncryptedEnvelope) -> Result<Vec<u8>> {
        let eph_bytes = decode_32(&env.eph_pub, "eph_pub")?;
        let nonce_bytes = URL_SAFE_NO_PAD
            .decode(&env.nonce)
            .context("invalid base64url nonce")?;
        if nonce_bytes.len() != 12 {
            return Err(anyhow!("nonce must be 12 bytes, got {}", nonce_bytes.len()));
        }
        let ciphertext = URL_SAFE_NO_PAD
            .decode(&env.ciphertext)
            .context("invalid base64url ciphertext")?;

        let my_secret = X25519Secret::from(self.x_secret);
        let eph_pub = X25519PublicKey::from(eph_bytes);
        let shared = my_secret.diffie_hellman(&eph_pub);
        let key = derive_key(shared.as_bytes());

        let cipher = ChaCha20Poly1305::new((&key).into());
        let nonce = Nonce::from_slice(&nonce_bytes);
        cipher
            .decrypt(nonce, ciphertext.as_ref())
            .map_err(|_| anyhow!("envelope decryption failed (auth tag mismatch)"))
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct EncryptedEnvelope {
    pub eph_pub: String,
    pub nonce: String,
    pub ciphertext: String,
}

/// Encrypt plaintext JSON to recipient's static X25519 public key.
/// Shared key derivation: SHA256("remotepc-v1|" || X25519_shared_secret)
/// Matches client-flutter `CryptoService.sealEnvelope` bit-for-bit.
pub fn seal_envelope(recipient_x25519_pub_b64: &str, plaintext: &[u8]) -> Result<EncryptedEnvelope> {
    let recipient_bytes = decode_32(recipient_x25519_pub_b64, "recipient_x25519_pub")?;
    let recipient_pub = X25519PublicKey::from(recipient_bytes);

    let eph_secret = EphemeralSecret::random_from_rng(OsRng);
    let eph_pub = X25519PublicKey::from(&eph_secret);
    let shared = eph_secret.diffie_hellman(&recipient_pub);
    let key = derive_key(shared.as_bytes());

    let mut nonce_bytes = [0u8; 12];
    OsRng.fill_bytes(&mut nonce_bytes);
    let nonce = Nonce::from_slice(&nonce_bytes);

    let cipher = ChaCha20Poly1305::new((&key).into());
    let ciphertext = cipher
        .encrypt(nonce, plaintext)
        .map_err(|_| anyhow!("envelope encryption failed"))?;

    Ok(EncryptedEnvelope {
        eph_pub: URL_SAFE_NO_PAD.encode(eph_pub.as_bytes()),
        nonce: URL_SAFE_NO_PAD.encode(nonce_bytes),
        ciphertext: URL_SAFE_NO_PAD.encode(ciphertext),
    })
}

pub fn verify_ed25519_b64(pub_b64: &str, message: &[u8], sig_b64: &str) -> Result<bool> {
    let pub_bytes = decode_32(pub_b64, "ed25519_pub")?;
    let sig_vec = URL_SAFE_NO_PAD
        .decode(sig_b64)
        .context("invalid base64url signature")?;
    let sig_bytes: [u8; 64] = sig_vec
        .try_into()
        .map_err(|_| anyhow!("ed25519 signature must be 64 bytes"))?;

    let verifying = VerifyingKey::from_bytes(&pub_bytes)
        .context("invalid ed25519 public key")?;
    let signature = Signature::from_bytes(&sig_bytes);
    Ok(verifying.verify(message, &signature).is_ok())
}

pub fn random_token_b64(len: usize) -> String {
    let mut bytes = vec![0u8; len];
    OsRng.fill_bytes(&mut bytes);
    URL_SAFE_NO_PAD.encode(bytes)
}

pub fn constant_time_eq(a: &str, b: &str) -> bool {
    let ab = a.as_bytes();
    let bb = b.as_bytes();
    if ab.len() != bb.len() {
        return false;
    }
    let mut diff = 0u8;
    for (x, y) in ab.iter().zip(bb.iter()) {
        diff |= x ^ y;
    }
    diff == 0
}

pub const QR_PREFIX: &str = "UD1:";
const QR_AAD: &[u8] = b"untouchdesk-qr-v1";
const QR_MASK_A: [u8; 32] = [
    0x55, 0x9E, 0x2A, 0xC1, 0x74, 0x3B, 0xF0, 0x8D,
    0x16, 0xA8, 0x62, 0xD9, 0x4F, 0x07, 0xE3, 0x91,
    0x2C, 0xB5, 0x7A, 0x48, 0xD3, 0x0E, 0x6F, 0xA4,
    0x97, 0x1D, 0x58, 0xC6, 0x32, 0xEB, 0x80, 0x41,
];
const QR_MASK_B: [u8; 32] = [
    0x3A, 0xF1, 0x49, 0x82, 0x1C, 0x6D, 0xA7, 0xE5,
    0x73, 0x20, 0x98, 0x4E, 0xB6, 0x51, 0x0C, 0xDF,
    0x84, 0x63, 0x2F, 0xB9, 0x15, 0x78, 0xCA, 0x3E,
    0x52, 0xE0, 0x9B, 0x44, 0x71, 0x1A, 0xD8, 0x67,
];

fn derive_qr_key() -> [u8; 32] {
    let mut seed = [0u8; 32];
    for i in 0..32 {
        seed[i] = QR_MASK_A[i] ^ QR_MASK_B[i];
    }
    let mut hasher = Sha256::new();
    hasher.update(seed);
    hasher.finalize().into()
}

/// Encrypt a QR pairing JSON payload into an opaque `UD1:<base64url>` string
/// so standard QR scanners cannot inspect URLs, IDs, or tokens.
/// Matches client-flutter `CryptoService.openQrPayload` bit-for-bit.
pub fn seal_qr_payload(plaintext: &[u8]) -> Result<String> {
    let mut nonce_bytes = [0u8; 12];
    OsRng.fill_bytes(&mut nonce_bytes);
    seal_qr_payload_with_nonce(plaintext, &nonce_bytes)
}

pub fn seal_qr_payload_with_nonce(plaintext: &[u8], nonce_bytes: &[u8; 12]) -> Result<String> {
    let key = derive_qr_key();
    let cipher = ChaCha20Poly1305::new((&key).into());
    let nonce = Nonce::from_slice(nonce_bytes);
    let ciphertext = cipher
        .encrypt(
            nonce,
            Payload {
                msg: plaintext,
                aad: QR_AAD,
            },
        )
        .map_err(|_| anyhow!("QR payload encryption failed"))?;

    let mut combined = Vec::with_capacity(12 + ciphertext.len());
    combined.extend_from_slice(nonce_bytes);
    combined.extend_from_slice(&ciphertext);
    Ok(format!("{QR_PREFIX}{}", URL_SAFE_NO_PAD.encode(combined)))
}

#[allow(dead_code)]
pub fn open_qr_payload(qr_raw: &str) -> Result<Vec<u8>> {
    let trimmed = qr_raw.trim();
    let encoded = trimmed
        .strip_prefix(QR_PREFIX)
        .ok_or_else(|| anyhow!("missing QR prefix"))?;
    let combined = URL_SAFE_NO_PAD
        .decode(encoded)
        .context("invalid base64url in QR payload")?;
    if combined.len() < 12 + 16 {
        return Err(anyhow!("QR payload too short"));
    }
    let (nonce_bytes, ciphertext) = combined.split_at(12);
    let key = derive_qr_key();
    let cipher = ChaCha20Poly1305::new((&key).into());
    let nonce = Nonce::from_slice(nonce_bytes);
    cipher
        .decrypt(
            nonce,
            Payload {
                msg: ciphertext,
                aad: QR_AAD,
            },
        )
        .map_err(|_| anyhow!("QR payload decryption failed"))
}

fn derive_key(shared_secret: &[u8]) -> [u8; 32] {
    let mut hasher = Sha256::new();
    hasher.update(b"remotepc-v1|");
    hasher.update(shared_secret);
    hasher.finalize().into()
}

fn decode_32(b64: &str, field: &str) -> Result<[u8; 32]> {
    let vec = URL_SAFE_NO_PAD
        .decode(b64)
        .with_context(|| format!("invalid base64url in {field}"))?;
    vec.try_into()
        .map_err(|_| anyhow!("{field} must be 32 bytes"))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::config::HostState;

    #[test]
    fn roundtrip_e2e_envelope_and_signature() {
        let (state, path) = HostState::load_or_create(Some("test-host".into())).unwrap();
        let _ = std::fs::remove_file(path);

        let id = HostIdentity::from_state(&state).unwrap();
        let payload = br#"{"t":"pair_request","hello":"rebahan"}"#;
        let env = seal_envelope(&id.x25519_pub_b64(), payload).unwrap();
        let opened = id.open_envelope(&env).unwrap();
        assert_eq!(opened, payload);

        let msg = b"auth-challenge-123";
        let sig = id.sign_b64(msg);
        assert!(verify_ed25519_b64(&id.ed25519_pub_b64(), msg, &sig).unwrap());
        assert!(!verify_ed25519_b64(&id.ed25519_pub_b64(), b"tampered", &sig).unwrap());
    }

    #[test]
    fn qr_payload_roundtrip_and_cross_lang_vector() {
        let sample = br#"{"v":1,"sig":"ws://192.168.1.9:8787/ws","sig_urls":["ws://192.168.1.9:8787/ws"],"host_id":"abc123","host_name":"fedora","host_x25519_pub":"xpub","host_ed25519_pub":"epub","pair_token":"tok","exp":1799999999}"#;
        let sealed = seal_qr_payload(sample).unwrap();
        assert!(sealed.starts_with(QR_PREFIX));
        assert!(!sealed.contains("192.168"));
        assert!(!sealed.contains("ws://"));
        assert!(!sealed.contains("host_id"));
        assert!(!sealed.contains("ed25519"));
        assert_eq!(open_qr_payload(&sealed).unwrap(), sample);

        // Plaintext JSON and tampered payloads must be rejected
        assert!(open_qr_payload(std::str::from_utf8(sample).unwrap()).is_err());
        let mut tampered = sealed.clone();
        tampered.pop();
        tampered.push(if sealed.ends_with('A') { 'B' } else { 'A' });
        assert!(open_qr_payload(&tampered).is_err());

        // Fixed nonce vector for Dart cross-verification
        let fixed_nonce: [u8; 12] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12];
        let vec_sealed = seal_qr_payload_with_nonce(sample, &fixed_nonce).unwrap();
        assert_eq!(open_qr_payload(&vec_sealed).unwrap(), sample);
        eprintln!("QR_CROSS_VECTOR={vec_sealed}");
    }
}
