use anyhow::{Result, Error};
use serde::{Deserialize, Serialize};
use proxmox_sys::fs::{file_read_optional_string, replace_file, CreateOptions};

pub const SAMBA_GLOBAL_CONFIG_FILENAME: &str = "/etc/proxmox-backup/samba-global.cfg";

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "kebab-case")]
pub enum SambaSecurityMode {
    User,
    Ads,
}

#[derive(Serialize, Deserialize, Clone, Debug)]
#[serde(rename_all = "kebab-case")]
pub struct SambaGlobalConfig {
    pub security: SambaSecurityMode,
    pub workgroup: String,
    pub realm: Option<String>,
    pub winbind_use_default_domain: bool,
}

impl Default for SambaGlobalConfig {
    fn default() -> Self {
        Self {
            security: SambaSecurityMode::User,
            workgroup: "WORKGROUP".to_string(),
            realm: None,
            winbind_use_default_domain: true,
        }
    }
}

pub fn config() -> Result<SambaGlobalConfig, Error> {
    match file_read_optional_string(SAMBA_GLOBAL_CONFIG_FILENAME)? {
        Some(content) => Ok(serde_json::from_str(&content)?),
        None => Ok(SambaGlobalConfig::default()),
    }
}

pub fn save_config(config: &SambaGlobalConfig) -> Result<(), Error> {
    let raw = serde_json::to_string_pretty(config)?;
    replace_file(SAMBA_GLOBAL_CONFIG_FILENAME, raw.as_bytes(), CreateOptions::new(), false)?;
    Ok(())
}
