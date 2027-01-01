use anyhow::{anyhow, Context, Result};
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use base64::Engine;
use chacha20poly1305::aead::{Aead, KeyInit, Payload};
use chacha20poly1305::{ChaCha20Poly1305, Nonce};
use rand::rngs::OsRng;
use rand::RngCore;
use sha2::{Digest, Sha256};
use std::env;
use std::fs;
use std::path::PathBuf;
use x25519_dalek::{EphemeralSecret, PublicKey, StaticSecret};

const APPLOG_MAGIC: &str = "APPLOG1:";
const APPLOG_DOMAIN: &[u8] = b"anugrahdev-applog-v1";
const APPLOG_KDF_PREFIX: &[u8] = b"anugrahdev-applog-v1|";

const LEGACY_UDLOG_MAGIC: &str = "UDLOG1:";
const LEGACY_UDLOG_DOMAIN: &[u8] = b"untouchdesk-udlog-v1";
const LEGACY_UDLOG_KDF_PREFIX: &[u8] = b"untouchdesk-udlog-v1|";

fn derive_key(kdf_prefix: &[u8], shared: &[u8]) -> [u8; 32] {
    let mut hasher = Sha256::new();
    hasher.update(kdf_prefix);
    hasher.update(shared);
    hasher.finalize().into()
}

fn default_private_key_path() -> Result<PathBuf> {
    let home = env::var("HOME")
        .or_else(|_| env::var("USERPROFILE"))
        .context("HOME/USERPROFILE environment variable not set")?;
    let base = PathBuf::from(home).join(".config");
    let candidates = [
        base.join("anugrahdev").join("applog_private.key"),
        base.join("untouchdesk-dev").join("udlog_private.key"),
    ];
    for c in &candidates {
        if c.exists() {
            return Ok(c.clone());
        }
    }
    Ok(candidates[0].clone())
}

fn decode_32(b64: &str, name: &str) -> Result<[u8; 32]> {
    let vec = URL_SAFE_NO_PAD
        .decode(b64.trim())
        .with_context(|| format!("invalid base64url in {name}"))?;
    vec.try_into()
        .map_err(|_| anyhow!("{name} must be exactly 32 bytes"))
}

fn cmd_keygen(key_path: PathBuf) -> Result<()> {
    if let Some(parent) = key_path.parent() {
        fs::create_dir_all(parent)?;
    }
    let mut secret_bytes = [0u8; 32];
    OsRng.fill_bytes(&mut secret_bytes);
    let secret = StaticSecret::from(secret_bytes);
    let public = PublicKey::from(&secret);

    let priv_b64 = URL_SAFE_NO_PAD.encode(secret_bytes);
    let pub_b64 = URL_SAFE_NO_PAD.encode(public.as_bytes());

    fs::write(&key_path, format!("{priv_b64}\n"))
        .with_context(|| format!("failed to write {}", key_path.display()))?;

    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        let _ = fs::set_permissions(&key_path, fs::Permissions::from_mode(0o600));
    }

    println!("PRIVATE_KEY_PATH={}", key_path.display());
    println!("PUBLIC_KEY={pub_b64}");
    Ok(())
}

fn open_applog(raw: &str, priv_key_bytes: [u8; 32]) -> Result<String> {
    let trimmed = raw.trim();
    let (encoded, domain, kdf_prefix) = if let Some(rest) = trimmed.strip_prefix(APPLOG_MAGIC) {
        (rest, APPLOG_DOMAIN, APPLOG_KDF_PREFIX)
    } else if let Some(rest) = trimmed.strip_prefix(LEGACY_UDLOG_MAGIC) {
        (rest, LEGACY_UDLOG_DOMAIN, LEGACY_UDLOG_KDF_PREFIX)
    } else {
        return Err(anyhow!(
            "File bukan format .applog / .udlog yang valid (prefix APPLOG1: atau UDLOG1: tidak ditemukan)."
        ));
    };

    let combined = URL_SAFE_NO_PAD
        .decode(encoded)
        .context("Isi file log rusak (base64url tidak valid).")?;
    if combined.len() < 32 + 12 + 16 {
        return Err(anyhow!("File log terlalu pendek atau terpotong."));
    }

    let eph_bytes: [u8; 32] = combined[..32].try_into().unwrap();
    let nonce_bytes = &combined[32..44];
    let ciphertext = &combined[44..];

    let my_secret = StaticSecret::from(priv_key_bytes);
    let eph_pub = PublicKey::from(eph_bytes);
    let shared = my_secret.diffie_hellman(&eph_pub);
    let key = derive_key(kdf_prefix, shared.as_bytes());

    let cipher = ChaCha20Poly1305::new((&key).into());
    let nonce = Nonce::from_slice(nonce_bytes);
    let clear = cipher
        .decrypt(
            nonce,
            Payload {
                msg: ciphertext,
                aad: domain,
            },
        )
        .map_err(|_| anyhow!("Dekripsi gagal — kunci privat tidak cocok atau file telah diubah."))?;

    String::from_utf8(clear).context("Hasil dekripsi bukan teks UTF-8 yang valid.")
}

#[allow(dead_code)]
fn seal_applog(pub_key_bytes: [u8; 32], plaintext: &[u8]) -> Result<String> {
    let recipient_pub = PublicKey::from(pub_key_bytes);
    let eph_secret = EphemeralSecret::random_from_rng(OsRng);
    let eph_pub = PublicKey::from(&eph_secret);
    let shared = eph_secret.diffie_hellman(&recipient_pub);
    let key = derive_key(APPLOG_KDF_PREFIX, shared.as_bytes());

    let mut nonce_bytes = [0u8; 12];
    OsRng.fill_bytes(&mut nonce_bytes);
    let cipher = ChaCha20Poly1305::new((&key).into());
    let ciphertext = cipher
        .encrypt(
            Nonce::from_slice(&nonce_bytes),
            Payload {
                msg: plaintext,
                aad: APPLOG_DOMAIN,
            },
        )
        .map_err(|_| anyhow!("encryption failed"))?;

    let mut combined = Vec::with_capacity(32 + 12 + ciphertext.len());
    combined.extend_from_slice(eph_pub.as_bytes());
    combined.extend_from_slice(&nonce_bytes);
    combined.extend_from_slice(&ciphertext);
    Ok(format!("{APPLOG_MAGIC}{}", URL_SAFE_NO_PAD.encode(combined)))
}

fn cmd_decrypt(file_path: PathBuf, key_path: PathBuf) -> Result<()> {
    let priv_b64 = fs::read_to_string(&key_path)
        .with_context(|| format!("Tidak dapat membaca kunci privat di {}", key_path.display()))?;
    let priv_bytes = decode_32(&priv_b64, "private_key")?;
    let raw = fs::read_to_string(&file_path)
        .with_context(|| format!("Tidak dapat membaca file {}", file_path.display()))?;
    let plaintext = open_applog(&raw, priv_bytes)?;
    print!("{plaintext}");
    Ok(())
}

fn main() -> Result<()> {
    let args: Vec<String> = env::args().collect();
    if args.len() < 2 {
        return Err(anyhow!(
            "Usage:\n  applog-decrypt keygen [private_key_path]\n  applog-decrypt decrypt <file.applog|.udlog> [private_key_path]"
        ));
    }

    match args[1].as_str() {
        "keygen" => {
            let key_path = if args.len() >= 3 {
                PathBuf::from(&args[2])
            } else {
                default_private_key_path()?
            };
            cmd_keygen(key_path)
        }
        "decrypt" => {
            if args.len() < 3 {
                return Err(anyhow!("Missing <file.applog> path"));
            }
            let file_path = PathBuf::from(&args[2]);
            let key_path = if args.len() >= 4 {
                PathBuf::from(&args[3])
            } else {
                default_private_key_path()?
            };
            cmd_decrypt(file_path, key_path)
        }
        other => Err(anyhow!("Unknown command: {other}")),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roundtrip_applog_format() {
        let mut priv_bytes = [0u8; 32];
        OsRng.fill_bytes(&mut priv_bytes);
        let pub_bytes = PublicKey::from(&StaticSecret::from(priv_bytes)).to_bytes();

        let sample = "=== DIAGNOSTIC REPORT ===\napp: zamzam\n";
        let sealed = seal_applog(pub_bytes, sample.as_bytes()).unwrap();
        assert!(sealed.starts_with(APPLOG_MAGIC));
        assert_eq!(open_applog(&sealed, priv_bytes).unwrap(), sample);
    }
}
