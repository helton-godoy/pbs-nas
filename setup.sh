#!/bin/bash
set -e

echo ">>> 🚀 Iniciando Setup: Ambiente de Desenvolvimento PBS-NAS (Hybrid Rust/Python logic)..."

# 1. PREPARAÇÃO DA "BIBLIOTECA DE REFERÊNCIA" (O Cérebro Local)
mkdir -p references
cd references

echo ">>> [1/4] Baixando a 'Verdade' (Lógica do TrueNAS Scale)..."
# Clonamos apenas o último commit para ser rápido (--depth 1)
git clone --depth 1 https://github.com/truenas/middleware.git || echo "Aviso: Falha ao clonar middleware"

echo ">>> [2/4] Baixando o ecossistema Proxmox (Para macros e tipos)..."
git clone --depth 1 https://git.proxmox.com/git/proxmox.git || echo "Aviso: Falha ao clonar proxmox lib"
git clone --depth 1 https://git.proxmox.com/git/proxmox-backup.git || echo "Aviso: Falha ao clonar pbs core"
git clone --depth 1 https://git.proxmox.com/git/proxmox-fuse.git || echo "Aviso: Falha ao clonar fuse"
cd ..

# 2. SCAFFOLDING DO PROJETO (Sua base existente)
echo ">>> [3/4] Criando estrutura de pastas do PBS..."
mkdir -p src/api2/config
mkdir -p src/config
mkdir -p src/tools
mkdir -p www/config

echo ">>> [4/4] Injetando código base existente..."

# --- Injeção: src/config/samba_global.rs ---
cat <<'EOF' > src/config/samba_global.rs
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
EOF

# --- Injeção: src/config/samba.rs (Versão Final com IDMAP Spec ranges) ---
cat <<'EOF' > src/config/samba.rs
use std::sync::LazyLock;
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
EOF

# --- Injeção: src/tools/zfs_helper.rs (Implementação final do Jules) ---
cat <<'EOF' > src/tools/zfs_helper.rs
use std::process::Command;
use anyhow::{bail, Context, Result};

/// Helper para aplicar flags de compatibilidade Windows/NFSv4 em Datasets ZFS.
/// Baseado na lógica do TrueNAS Scale (Linux), mas adaptado para Proxmox (Debian/ZoL).
///
/// Diretiva de Adaptação:
/// - acltype=posixacl (Substitui nfsv4 do TrueNAS para compatibilidade Linux/Samba padrão)
/// - xattr=sa (Performance)
/// - aclinherit=passthrough (Lógica original do TrueNAS)
pub fn apply_zfs_nas_flags(dataset: &str) -> Result<()> {
    let output = Command::new("zfs")
        .arg("set")
        .arg("acltype=posixacl")
        .arg("xattr=sa")
        .arg("aclinherit=passthrough")
        .arg(dataset)
        .output()
        .with_context(|| format!("Falha ao executar comando zfs set para o dataset '{}'", dataset))?;

    if !output.status.success() {
        let error_msg = String::from_utf8_lossy(&output.stderr);
        bail!("Erro ao configurar flags ZFS no dataset '{}': {}", dataset, error_msg.trim());
    }

    Ok(())
}
EOF

# --- Injeção: src/api2/config/samba.rs (Implementação da API com Join route renomeada) ---
cat <<'EOF' > src/api2/config/samba.rs
use std::process::Command;
use anyhow::{Error, Result, Context};
use serde::{Deserialize, Serialize};
use serde_json::Value;

use proxmox_router::{Router, RpcEnvironment, Permission};
use proxmox_schema::api;

use pbs_api_types::{
    PROXMOX_CONFIG_DIGEST_SCHEMA,
};

use crate::config::samba::{self, SambaShare};
use crate::config::samba_global::{self, SambaGlobalConfig, SambaSecurityMode};

#[api(
    input: {
        properties: {
            name: {
                schema: samba::SAMBA_SHARE_ID_SCHEMA,
            },
        },
    },
    returns: {
        type: SambaShare,
    },
    access: {
        permission: &Permission::Privilege(&["config", "samba"], 0, false), // Ajustar permissões reais
    },
)]
/// Get a single Samba share configuration.
pub fn get_share(name: String, _rpcenv: &mut dyn RpcEnvironment) -> Result<SambaShare, Error> {
    let (config, _digest) = samba::config()?;
    let share: SambaShare = config.lookup("samba-share", &name)?;
    Ok(share)
}

#[api(
    input: {
        properties: {},
    },
    returns: {
        description: "List of Samba shares.",
        type: Array,
        items: { type: SambaShare },
    },
    access: {
        permission: &Permission::Privilege(&["config", "samba"], 0, false),
    },
)]
/// List all Samba shares.
pub fn list_shares(_rpcenv: &mut dyn RpcEnvironment) -> Result<Vec<SambaShare>, Error> {
    let (config, _digest) = samba::config()?;
    let shares = config.convert_to_typed_array("samba-share")?;
    Ok(shares)
}

#[api(
    protected: true,
    input: {
        properties: {
            name: {
                schema: samba::SAMBA_SHARE_ID_SCHEMA,
            },
            path: {
                type: String,
                description: "Path to the directory to share.",
            },
            comment: {
                type: String,
                optional: true,
                description: "Comment for the share.",
            },
        },
    },
    returns: { type: String },
    access: {
        permission: &Permission::Privilege(&["config", "samba"], 0, false),
    },
)]
/// Create a new Samba share.
pub fn create_share(
    name: String,
    path: String,
    comment: Option<String>,
    _rpcenv: &mut dyn RpcEnvironment,
) -> Result<String, Error> {
    let _lock = proxmox_sys::fs::lock_file(samba::SAMBA_CONFIG_FILENAME, None, Some(std::time::Duration::from_secs(5)))?;

    let (mut config, _digest) = samba::config()?;

    if config.sections.get(&name).is_some() {
        anyhow::bail!("Samba share '{}' already exists.", name);
    }

    // --- INTEGRATION: ZFS HELPER ---
    // Apply ZFS NAS flags to the dataset path.
    // If it fails (e.g. not a ZFS dataset), we log a warning but proceed.
    match crate::tools::zfs_helper::apply_zfs_nas_flags(&path) {
        Ok(_) => {},
        Err(e) => {
            eprintln!("Warning: Failed to apply ZFS NAS flags to '{}': {}", path, e);
            // We proceed as per requirement.
        }
    }
    // -------------------------------

    let share = SambaShare {
        name: name.clone(),
        path,
        comment,
    };

    config.set_data(&name, "samba-share", &share)?;

    samba::save_config(&config)?;
    samba::apply_config()?; // Apply immediately

    Ok(name)
}

#[api(
    protected: true,
    input: {
        properties: {
            name: {
                schema: samba::SAMBA_SHARE_ID_SCHEMA,
            },
            path: {
                type: String,
                optional: true,
            },
            comment: {
                type: String,
                optional: true,
            },
            delete: {
                description: "List of properties to delete.",
                type: Array,
                optional: true,
                items: {
                    type: String,
                    description: "Property name.",
                }
            },
            digest: {
                schema: PROXMOX_CONFIG_DIGEST_SCHEMA,
                optional: true,
            },
        },
    },
    access: {
        permission: &Permission::Privilege(&["config", "samba"], 0, false),
    },
)]
/// Update a Samba share.
pub fn update_share(
    name: String,
    path: Option<String>,
    comment: Option<String>,
    delete: Option<Vec<String>>,
    digest: Option<String>,
    _rpcenv: &mut dyn RpcEnvironment,
) -> Result<(), Error> {
    let _lock = proxmox_sys::fs::lock_file(samba::SAMBA_CONFIG_FILENAME, None, Some(std::time::Duration::from_secs(5)))?;

    let (mut config, expected_digest) = samba::config()?;

    if let Some(digest) = digest {
        let digest = proxmox_sys::hex_to_digest(&digest)?;
        crate::tools::detect_modified_configuration_file(&digest, &expected_digest)?;
    }

    let mut data: SambaShare = config.lookup("samba-share", &name)?;

    if let Some(delete) = delete {
        for prop in delete {
            match prop.as_str() {
                "comment" => data.comment = None,
                _ => anyhow::bail!("unknown property '{}'", prop),
            }
        }
    }

    if let Some(path) = path {
        data.path = path;
         match crate::tools::zfs_helper::apply_zfs_nas_flags(&data.path) {
            Ok(_) => {},
            Err(e) => eprintln!("Warning: Failed to apply ZFS NAS flags: {}", e),
        }
    }
    if let Some(comment) = comment {
        data.comment = Some(comment);
    }

    config.set_data(&name, "samba-share", &data)?;

    samba::save_config(&config)?;
    samba::apply_config()?;

    Ok(())
}

#[api(
    protected: true,
    input: {
        properties: {
            name: {
                schema: samba::SAMBA_SHARE_ID_SCHEMA,
            },
            digest: {
                schema: PROXMOX_CONFIG_DIGEST_SCHEMA,
                optional: true,
            },
        },
    },
    access: {
        permission: &Permission::Privilege(&["config", "samba"], 0, false),
    },
)]
/// Delete a Samba share.
pub fn delete_share(
    name: String,
    digest: Option<String>,
    _rpcenv: &mut dyn RpcEnvironment,
) -> Result<(), Error> {
    let _lock = proxmox_sys::fs::lock_file(samba::SAMBA_CONFIG_FILENAME, None, Some(std::time::Duration::from_secs(5)))?;

    let (mut config, expected_digest) = samba::config()?;

    if let Some(digest) = digest {
        let digest = proxmox_sys::hex_to_digest(&digest)?;
        crate::tools::detect_modified_configuration_file(&digest, &expected_digest)?;
    }

    if config.sections.remove(&name).is_none() {
        anyhow::bail!("Samba share '{}' does not exist.", name);
    }

    samba::save_config(&config)?;
    samba::apply_config()?;

    Ok(())
}

#[api(
    protected: true,
    input: {
        properties: {
            realm: { type: String, description: "Active Directory Realm (e.g. example.com)" },
            username: { type: String, description: "Domain Admin Username" },
            password: { type: String, description: "Domain Admin Password" },
            ou: { type: String, optional: true, description: "Target Organizational Unit" },
        },
    },
    access: {
        permission: &Permission::Privilege(&["config", "samba"], 0, false),
    },
)]
/// Join Active Directory Domain.
pub fn join(
    realm: String,
    username: String,
    password: String,
    ou: Option<String>,
    _rpcenv: &mut dyn RpcEnvironment,
) -> Result<(), Error> {
    // 1. Executar net ads join
    let mut cmd = Command::new("net");
    cmd.arg("ads").arg("join");
    cmd.arg("-U").arg(format!("{}%{}", username, password));
    cmd.arg(&realm);

    if let Some(ou_path) = ou {
        cmd.arg(format!("createcomputer={}", ou_path));
    }

    let output = cmd.output().with_context(|| "Failed to execute net ads join")?;

    if !output.status.success() {
        let error_msg = String::from_utf8_lossy(&output.stderr);
        anyhow::bail!("Domain join failed: {}", error_msg.trim());
    }

    // 2. Atualizar SambaGlobalConfig
    let mut global_config = samba_global::config()?;
    global_config.security = SambaSecurityMode::Ads;
    global_config.realm = Some(realm.clone());

    if let Some(short_domain) = realm.split('.').next() {
        global_config.workgroup = short_domain.to_uppercase();
    }

    samba_global::save_config(&global_config)?;

    // 3. Aplicar Config (Reload services)
    samba::apply_config()?;

    Ok(())
}

const ITEM_ROUTER: Router = Router::new()
    .get(&API_METHOD_GET_SHARE)
    .put(&API_METHOD_UPDATE_SHARE)
    .delete(&API_METHOD_DELETE_SHARE);

pub const ROUTER: Router = Router::new()
    .get(&API_METHOD_LIST_SHARES)
    .post(&API_METHOD_CREATE_SHARE)
    .post(&API_METHOD_JOIN) // POST /join
    .match_all("name", &ITEM_ROUTER);
EOF

# --- WIRING: mod.rs e Build Files ---

cat <<'EOF' > src/api2/config/mod.rs
use proxmox_router::{Router, list_subdirs_api_method, SubdirMap};
use proxmox_sys::sortable;

pub mod samba;

#[sortable]
const SUBDIRS: SubdirMap = &[
    ("samba", &samba::ROUTER),
];

pub const ROUTER: Router = Router::new()
    .get(&list_subdirs_api_method!(SUBDIRS))
    .subdirs(SUBDIRS);
EOF

cat <<'EOF' > src/config/mod.rs
pub mod samba;
pub mod samba_global;
EOF

cat <<'EOF' > src/tools/mod.rs
pub mod zfs_helper;
EOF

cat <<'EOF' > Cargo.toml
[package]
name = "proxmox-backup"
version = "3.0.0-dev"
edition = "2021"
authors = ["Proxmox Support Team <support@proxmox.com>"]
description = "Proxmox Backup Server"

[dependencies]
anyhow = "1.0"
serde = { version = "1.0", features = ["derive"] }
serde_json = "1.0"
nix = "0.26" # Required for permission handling in samba config
openssl = "0.10" # Used for sha256 digest

# Proxmox crates (Mocked versions or assumed local path in real build)
proxmox-sys = "0.5"
proxmox-router = "2.0"
proxmox-schema = "2.0"
proxmox-section-config = "1.0"
pbs-api-types = "1.0"
EOF

cat <<'EOF' > www/Makefile
JSSRC += config/SambaShareModel.js \
	 config/SambaEditWindow.js \
	 config/AdJoinWindow.js \
	 config/SambaGlobalView.js \
	 config/SambaView.js
EOF

# --- FRONTEND FILES ---

cat <<'EOF' > www/config/SambaShareModel.js
Ext.define('PBS.config.SambaShareModel', {
    extend: 'Ext.data.Model',
    fields: [
        'name', 'path', 'comment',
        { name: 'digest', type: 'string' }
    ],
    idProperty: 'name',
    proxy: {
        type: 'proxmox',
        url: '/api2/json/config/samba',
    },
});
EOF

cat <<'EOF' > www/config/SambaEditWindow.js
Ext.define('PBS.config.SambaEditWindow', {
    extend: 'Proxmox.window.Edit',
    alias: 'widget.pbsSambaEditWindow',
    mixins: ['Proxmox.Mixin.CBind'],

    onlineHelp: 'samba_server', // Placeholder

    subject: gettext('Samba Share'),
    isAdd: true,

    items: [
        {
            xtype: 'inputpanel',
            items: [
                {
                    xtype: 'pmxDisplayEditField',
                    name: 'name',
                    fieldLabel: gettext('Share Name'),
                    allowBlank: false,
                    cbind: {
                        editable: '{isAdd}',
                    },
                },
                {
                    xtype: 'textfield',
                    name: 'path',
                    fieldLabel: gettext('Path'),
                    allowBlank: false,
                    emptyText: '/mnt/datastore/...',
                },
                {
                    xtype: 'textfield',
                    name: 'comment',
                    fieldLabel: gettext('Comment'),
                    allowBlank: true,
                },
            ],
        },
    ],
});
EOF

cat <<'EOF' > www/config/AdJoinWindow.js
Ext.define('PBS.config.AdJoinWindow', {
    extend: 'Proxmox.window.Edit',
    alias: 'widget.pbsAdJoinWindow',

    title: gettext('Join Active Directory'),
    url: '/api2/json/config/samba/join',
    method: 'POST',
    isAdd: true,
    submitText: gettext('Join Domain'),

    items: [
        {
            xtype: 'inputpanel',
            items: [
                {
                    xtype: 'textfield',
                    name: 'realm',
                    fieldLabel: gettext('Realm'),
                    allowBlank: false,
                    emptyText: 'EXAMPLE.COM',
                },
                {
                    xtype: 'textfield',
                    name: 'username',
                    fieldLabel: gettext('Domain Admin User'),
                    allowBlank: false,
                    value: 'Administrator',
                },
                {
                    xtype: 'textfield',
                    inputType: 'password',
                    name: 'password',
                    fieldLabel: gettext('Password'),
                    allowBlank: false,
                },
                {
                    xtype: 'textfield',
                    name: 'ou',
                    fieldLabel: gettext('Organizational Unit (OU)'),
                    allowBlank: true,
                    emptyText: 'Optional',
                },
            ],
        },
    ],

    waitMsgTarget: true,
});
EOF

cat <<'EOF' > www/config/SambaGlobalView.js
Ext.define('PBS.config.SambaGlobalView', {
    extend: 'Proxmox.panel.InputPanel',
    alias: 'widget.pbsSambaGlobalView',

    items: [
        {
            xtype: 'displayfield',
            name: 'workgroup',
            fieldLabel: gettext('Workgroup'),
            value: 'WORKGROUP', // Placeholder
        },
        {
            xtype: 'displayfield',
            name: 'security', // Mapping to status
            fieldLabel: gettext('Status'),
            value: 'User Mode', // Placeholder
            renderer: function(value) {
                if (value === 'Ads') return 'Active Directory';
                return 'User Mode';
            }
        },
    ],

    tbar: [
        {
            text: gettext('Join Domain'),
            handler: function() {
                Ext.create('PBS.config.AdJoinWindow', {
                    listeners: {
                        destroy: function() {
                            // Reload logic would go here
                            // me.reload();
                        }
                    }
                }).show();
            }
        }
    ]
});
EOF

cat <<'EOF' > www/config/SambaView.js
Ext.define('PBS.config.SambaView', {
    extend: 'Ext.tab.Panel',
    alias: 'widget.pbsSambaView',

    title: gettext('Samba'),

    tools: [
        {
            type: 'gear',
            handler: function() {
                // Placeholder for future actions
            }
        }
    ],

    items: [
        {
            title: gettext('Shares'),
            xtype: 'gridpanel',

            controller: {
                xclass: 'Ext.app.ViewController',
                onAdd: function() {
                    var me = this;
                    Ext.create('PBS.config.SambaEditWindow', {
                        method: 'POST',
                        url: '/api2/json/config/samba',
                        listeners: {
                            destroy: function() {
                                me.getView().getStore().reload();
                            },
                        },
                    }).show();
                },
                onEdit: function() {
                    var me = this;
                    var view = me.getView();
                    var selection = view.getSelection();
                    if (selection.length < 1) return;

                    Ext.create('PBS.config.SambaEditWindow', {
                        method: 'PUT',
                        url: '/api2/json/config/samba/' + selection[0].data.name,
                        name: selection[0].data.name,
                        listeners: {
                            destroy: function() {
                                view.getStore().reload();
                            },
                        },
                        autoLoad: true,
                    }).show();
                },
            },

            store: {
                model: 'PBS.config.SambaShareModel',
                autoLoad: true,
            },

            tbar: [
                {
                    text: gettext('Add'),
                    handler: 'onAdd',
                },
                '-',
                {
                    xtype: 'proxmoxButton',
                    text: gettext('Edit'),
                    handler: 'onEdit',
                    disabled: true,
                },
                {
                    xtype: 'proxmoxStdRemoveButton',
                    baseurl: '/api2/json/config/samba',
                    callback: function() {
                        this.up('grid').getStore().reload();
                    },
                },
            ],

            columns: [
                {
                    header: gettext('Name'),
                    dataIndex: 'name',
                    flex: 1,
                    renderer: Ext.String.htmlEncode,
                },
                {
                    header: gettext('Path'),
                    dataIndex: 'path',
                    flex: 2,
                    renderer: Ext.String.htmlEncode,
                },
                {
                    header: gettext('Comment'),
                    dataIndex: 'comment',
                    flex: 2,
                    renderer: Ext.String.htmlEncode,
                },
            ],

            listeners: {
                itemdblclick: 'onEdit',
            },
        },
        {
            title: gettext('Global Settings / AD'),
            xtype: 'pbsSambaGlobalView',
        }
    ]
});
EOF

echo ">>> ✅ Setup concluído! O repositório TrueNAS Middleware está disponível em 'references/middleware'."
