use std::process::Command;
use anyhow::{Context, Result, Error};
use serde::{Deserialize, Serialize};
use proxmox_schema::{api, ApiType, Schema, StringSchema, Updater};
use proxmox_section_config::{SectionConfig, SectionConfigData, SectionConfigPlugin};
use std::path::Path;
use pbs_api_types::PROXMOX_SAFE_ID_FORMAT;
use crate::config::samba_global::{self, SambaGlobalConfig, SambaSecurityMode};

// MOCK: Imports para compilação isolada na VM do agente
pub mod mock_sys {
    pub fn file_read_optional_string(_p: &str) -> Result<Option<String>, anyhow::Error> { Ok(None) }
    pub fn replace_file(_p: &str, d: &[u8], _o: impl Any, _b: bool) -> Result<(), anyhow::Error> {
        println!("MOCK WRITE: {} bytes to {}", d.len(), _p);
        Ok(())
    }
    pub trait Any {}
    impl Any for super::CreateOptions {}

    // Mock digest
    pub fn sha256(_d: &[u8]) -> [u8; 32] { [0u8; 32] }
}
use mock_sys::*;
pub struct CreateOptions;
impl CreateOptions { pub fn new() -> Self { Self } }

pub static CONFIG: LazyLock<SectionConfig> = LazyLock::new(init);
pub const SAMBA_CONFIG_FILENAME: &str = "/etc/proxmox-backup/samba.cfg";
pub const SAMBA_ETC_CONF: &str = "/etc/samba/smb.conf";

fn init() -> SectionConfig {
    let mut config = SectionConfig::new(&SAMBA_SHARE_ID_SCHEMA);
    let samba_share_schema = match &SambaShare::API_SCHEMA {
        Schema::Object(schema) => schema,
        _ => unreachable!(),
    };
    let plugin = SectionConfigPlugin::new(
        "samba-share".to_string(),
        Some("name".to_string()),
        samba_share_schema as &(dyn proxmox_schema::ObjectSchemaType + Send + Sync),
    );
    config.register_plugin(plugin);
    config
}

pub const SAMBA_SHARE_ID_SCHEMA: Schema = StringSchema::new("Samba Share Identifier")
    .format(&PROXMOX_SAFE_ID_FORMAT)
    .min_length(1)
    .max_length(64)
    .schema();

#[api(
    properties: {
        name: { schema: SAMBA_SHARE_ID_SCHEMA },
        path: { type: String },
        comment: { type: String, optional: true },
    },
)]
#[derive(Serialize, Deserialize, Updater, Clone, Debug)]
#[serde(rename_all = "kebab-case")]
pub struct SambaShare {
    #[updater(skip)]
    pub name: String,
    pub path: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub comment: Option<String>,
}

pub fn config() -> Result<(SectionConfigData, [u8; 32]), Error> {
    let content = file_read_optional_string(SAMBA_CONFIG_FILENAME)?
        .unwrap_or_else(|| "".to_string());

    let digest = mock_sys::sha256(content.as_bytes());
    let data = CONFIG.parse(SAMBA_CONFIG_FILENAME, &content)?;
    Ok((data, digest))
}

pub fn save_config(config: &SectionConfigData) -> Result<(), Error> {
    let raw = CONFIG.write(SAMBA_CONFIG_FILENAME, config)?;
    replace_file(SAMBA_CONFIG_FILENAME, raw.as_bytes(), CreateOptions::new(), false)?;
    Ok(())
}

pub fn apply_config() -> Result<(), Error> {
    let (config, _) = config()?;
    let shares: Vec<SambaShare> = config.convert_to_typed_array("samba-share")?;

    // Load global config (defaults to User/WORKGROUP if missing)
    let global_config = samba_global::config().unwrap_or_default();

    let content = generate_smb_conf_content(&shares, &global_config);
    replace_file(SAMBA_ETC_CONF, content.as_bytes(), CreateOptions::new(), false)?;

    // Reload services
    let mut cmd = Command::new("systemctl");
    cmd.arg("reload").arg("smbd").arg("nmbd");

    match cmd.output() {
        Ok(output) => {
             if !output.status.success() {
                let err_msg = String::from_utf8_lossy(&output.stderr);
                eprintln!("Warning: Failed to reload samba services: {}", err_msg);
            }
        },
        Err(e) => {
             eprintln!("Warning: Failed to execute systemctl: {}", e);
        }
    }

    Ok(())
}

pub fn generate_smb_conf_content(shares: &[SambaShare], global: &SambaGlobalConfig) -> String {
    let mut content = String::new();

    content.push_str("[global]\n");
    content.push_str(&format!("    workgroup = {}\n", global.workgroup));
    content.push_str("    server string = Proxmox Backup NAS\n");
    content.push_str("    use sendfile = yes\n");
    content.push_str("    # VFS Objects Críticos para Apple/Windows\n");
    content.push_str("    vfs objects = fruit streams_xattr acl_xattr\n");
    content.push_str("    fruit:metadata = stream\n");
    content.push_str("    fruit:model = MacSamba\n");

    match global.security {
        SambaSecurityMode::User => {
            content.push_str("    security = user\n");
        }
        SambaSecurityMode::Ads => {
            content.push_str("    security = ads\n");
            if let Some(realm) = &global.realm {
                content.push_str(&format!("    realm = {}\n", realm));
            }

            // TrueNAS-style IDMAP logic (UPDATED TO SPEC)
            // Default (tdb): 100000-299999
            content.push_str("    idmap config * : backend = tdb\n");
            content.push_str("    idmap config * : range = 100000-299999\n");

            // Domain (rid): 3000000-9000000
            content.push_str(&format!("    idmap config {} : backend = rid\n", global.workgroup));
            content.push_str(&format!("    idmap config {} : range = 3000000-9000000\n", global.workgroup));

            content.push_str("    template shell = /bin/bash\n");
            content.push_str("    template homedir = /home/%U\n");

            if global.winbind_use_default_domain {
                content.push_str("    winbind use default domain = yes\n");
            }
        }
    }

    content.push_str("\n");

    for share in shares {
        content.push_str(&format!("[{}]\n", share.name));
        content.push_str(&format!("    path = {}\n", share.path));
        content.push_str("    inherit acls = yes\n");
    }
    content
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_generate_smb_conf_user_mode() {
        let global = SambaGlobalConfig {
            security: SambaSecurityMode::User,
            workgroup: "WORKGROUP".to_string(),
            realm: None,
            winbind_use_default_domain: true,
        };
        let shares = vec![];

        let conf = generate_smb_conf_content(&shares, &global);

        assert!(conf.contains("security = user"));
        assert!(conf.contains("workgroup = WORKGROUP"));
        assert!(conf.contains("vfs objects = fruit streams_xattr acl_xattr"));
        assert!(!conf.contains("security = ads"));
    }

    #[test]
    fn test_generate_smb_conf_ad_mode() {
        let global = SambaGlobalConfig {
            security: SambaSecurityMode::Ads,
            workgroup: "TEST".to_string(),
            realm: Some("TEST.LAB".to_string()),
            winbind_use_default_domain: true,
        };
        let shares = vec![];

        let conf = generate_smb_conf_content(&shares, &global);

        // Assert Critical Settings
        assert!(conf.contains("security = ads"));
        assert!(conf.contains("realm = TEST.LAB"));
        assert!(conf.contains("workgroup = TEST"));

        // Assert IDMAP Ranges (Strict check from Spec)
        // Default TDB: 100000-299999
        assert!(conf.contains("idmap config * : backend = tdb"));
        assert!(conf.contains("idmap config * : range = 100000-299999"));

        // Domain RID: 3000000-9000000
        assert!(conf.contains("idmap config TEST : backend = rid"));
        assert!(conf.contains("idmap config TEST : range = 3000000-9000000"));

        assert!(conf.contains("winbind use default domain = yes"));
    }
}
