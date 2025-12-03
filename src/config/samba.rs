use std::sync::LazyLock;
use anyhow::{Result, Error};
use serde::{Deserialize, Serialize};
use proxmox_schema::{api, ApiType, Schema, StringSchema, Updater};
use proxmox_section_config::{SectionConfig, SectionConfigData, SectionConfigPlugin};
use std::path::Path;
use pbs_api_types::PROXMOX_SAFE_ID_FORMAT;

// MOCK: Imports para compilação isolada na VM do agente
pub mod mock_sys {
    pub fn file_read_optional_string(_p: &str) -> Result<Option<String>, anyhow::Error> { Ok(None) }
    pub fn replace_file(_p: &str, _d: &[u8], _o: impl Any, _b: bool) -> Result<(), anyhow::Error> { Ok(()) }
    pub trait Any {}
    impl Any for super::CreateOptions {}
}
use mock_sys::*;
pub struct CreateOptions;
impl CreateOptions { pub fn new() -> Self { Self } }

pub static CONFIG: LazyLock<SectionConfig> = LazyLock::new(init);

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

pub fn generate_smb_conf_content(shares: &[SambaShare]) -> String {
    let mut content = String::new();
    // BASEADO NO TEMPLATE DO TRUENAS SCALE
    content.push_str("[global]\n");
    content.push_str("    workgroup = WORKGROUP\n");
    content.push_str("    server string = Proxmox Backup NAS\n");
    content.push_str("    security = user\n");
    content.push_str("    use sendfile = yes\n");
    content.push_str("    # VFS Objects Críticos para Apple/Windows\n");
    content.push_str("    vfs objects = fruit streams_xattr acl_xattr\n");
    content.push_str("    fruit:metadata = stream\n");
    content.push_str("    fruit:model = MacSamba\n");
    content.push_str("\n");

    for share in shares {
        content.push_str(&format!("[{}]\n", share.name));
        content.push_str(&format!("    path = {}\n", share.path));
        content.push_str("    inherit acls = yes\n");
    }
    content
}
