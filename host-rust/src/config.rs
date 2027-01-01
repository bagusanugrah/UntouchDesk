use std::collections::HashMap;
use std::fs;
use std::path::PathBuf;
use std::time::{SystemTime, UNIX_EPOCH};

use anyhow::{Context, Result};
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use base64::Engine;
use ed25519_dalek::SigningKey;
use rand::rngs::OsRng;
use rand::RngCore;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TrustedDevice {
    pub device_id: String,
    pub device_name: String,
    pub x25519_pub: String,
    pub ed25519_pub: String,
    pub paired_at: u64,
    pub last_seen_at: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct HostState {
    pub host_id: String,
    pub host_name: String,
    pub ed25519_seed: String,
    pub x25519_secret: String,
    #[serde(default)]
    pub portal_restore_token: Option<String>,
    pub trusted_devices: HashMap<String, TrustedDevice>,
}

impl HostState {
    pub fn config_path() -> Result<PathBuf> {
        let base = if cfg!(windows) {
            std::env::var_os("APPDATA")
                .map(PathBuf::from)
                .unwrap_or_else(|| PathBuf::from("."))
        } else {
            std::env::var_os("XDG_CONFIG_HOME")
                .map(PathBuf::from)
                .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".config")))
                .unwrap_or_else(|| PathBuf::from("."))
        };
        Ok(base.join("remote-pc").join("host_state.json"))
    }

    pub fn load_or_create(custom_name: Option<String>) -> Result<(Self, PathBuf)> {
        let path = Self::config_path()?;
        if path.exists() {
            let raw = fs::read_to_string(&path)
                .with_context(|| format!("failed reading host state at {}", path.display()))?;
            let mut state: Self = serde_json::from_str(&raw)?;
            if let Some(name) = custom_name {
                state.host_name = name;
                state.save(&path)?;
            }
            return Ok((state, path));
        }

        let ed_key = SigningKey::generate(&mut OsRng);
        let ed_pub = ed_key.verifying_key().to_bytes();

        let mut x_bytes = [0u8; 32];
        OsRng.fill_bytes(&mut x_bytes);

        let mut hasher = Sha256::new();
        hasher.update(ed_pub);
        let digest = hasher.finalize();
        let host_id = digest[..8]
            .iter()
            .map(|b| format!("{b:02x}"))
            .collect::<String>();

        let host_name = custom_name
            .or_else(|| std::env::var("HOSTNAME").ok())
            .or_else(|| std::env::var("COMPUTERNAME").ok())
            .unwrap_or_else(|| {
                if cfg!(windows) {
                    "windows-pc".to_string()
                } else {
                    "linux-pc".to_string()
                }
            });

        let state = Self {
            host_id,
            host_name,
            ed25519_seed: URL_SAFE_NO_PAD.encode(ed_key.to_bytes()),
            x25519_secret: URL_SAFE_NO_PAD.encode(x_bytes),
            portal_restore_token: None,
            trusted_devices: HashMap::new(),
        };
        state.save(&path)?;
        Ok((state, path))
    }

    pub fn save(&self, path: &PathBuf) -> Result<()> {
        if let Some(parent) = path.parent() {
            fs::create_dir_all(parent)?;
        }
        let json = serde_json::to_string_pretty(self)?;
        fs::write(path, json)?;

        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            let _ = fs::set_permissions(path, fs::Permissions::from_mode(0o600));
        }
        Ok(())
    }

    pub fn revoke_device(&mut self, device_id: &str, path: &PathBuf) -> Result<bool> {
        let removed = self.trusted_devices.remove(device_id).is_some();
        if removed {
            self.save(path)?;
        }
        Ok(removed)
    }
}

pub fn now_unix_secs() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_secs()
}

pub fn now_unix_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_millis() as u64
}
