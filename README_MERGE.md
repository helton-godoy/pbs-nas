# Manual de Merge: PBS Enterprise NAS Module

Este guia instrui como integrar o módulo "PBS-NAS" (Samba + AD + ZFS) ao repositório oficial do Proxmox Backup Server.

## 1. Instalação de Pacotes (Debian/Proxmox)

Para que o suporte a Active Directory e ACLs funcione corretamente, instale os seguintes pacotes no sistema base:

```bash
apt update
apt install samba winbind libnss-winbind libpam-winbind krb5-user
```

## 2. Estrutura de Arquivos (File Placement)

Copie os arquivos gerados para a árvore de diretórios do projeto `proxmox-backup`:

### Backend (Rust)
* `src/api2/config/samba.rs` -> (Nova API endpoint)
* `src/api2/config/mod.rs` -> (Se já existir, veja seção de edição. Se não, copie)
* `src/config/samba.rs` -> (Lógica de configuração e geração do smb.conf)
* `src/config/samba_global.rs` -> (Configuração global de domínio)
* `src/config/mod.rs` -> (Se já existir, veja seção de edição. Se não, copie)
* `src/tools/zfs_helper.rs` -> (Helper para aplicar flags ZFS)
* `src/tools/mod.rs` -> (Se já existir, veja seção de edição. Se não, copie)

### Frontend (ExtJS)
Copie para `www/config/`:
* `www/config/SambaView.js`
* `www/config/SambaGlobalView.js`
* `www/config/SambaShareModel.js`
* `www/config/SambaEditWindow.js`
* `www/config/AdJoinWindow.js`

## 3. Edição de Módulos (Wiring)

Se os arquivos de módulo (`mod.rs`) ou Makefiles já existirem, adicione as seguintes linhas:

### `src/api2/config/mod.rs`
Registre o módulo e a rota:
```rust
pub mod samba;

const SUBDIRS: SubdirMap = &[
    // ... outras rotas
    ("samba", &samba::ROUTER),
];
```

### `src/config/mod.rs`
Registre os módulos de configuração:
```rust
pub mod samba;
pub mod samba_global;
```

### `src/tools/mod.rs`
Registre o helper ZFS:
```rust
pub mod zfs_helper;
```

### `Cargo.toml`
Adicione as dependências necessárias se não existirem:
```toml
[dependencies]
nix = "0.26"  # Necessário para manipulação de permissões
```

### `www/Makefile`
Adicione os arquivos JS à variável `JSSRC` para que sejam compilados/minificados:
```makefile
JSSRC += config/SambaShareModel.js \
	 config/SambaEditWindow.js \
	 config/AdJoinWindow.js \
	 config/SambaGlobalView.js \
	 config/SambaView.js
```

## 4. Configuração de Sistema e Ativação

### Serviços
Habilite e inicie o serviço `winbind` (necessário para AD):
```bash
systemctl enable winbind
systemctl start winbind
```

### Arquivos de Configuração
O sistema criará automaticamente os seguintes arquivos ao ser usado:
* `/etc/proxmox-backup/samba.cfg` (Lista de Shares)
* `/etc/proxmox-backup/samba-global.cfg` (Configuração de Domínio/Segurança)
* `/etc/samba/smb.conf` (Gerado automaticamente - NÃO EDITE MANUALMENTE)

### ZFS
Ao criar um share via API, o sistema tentará aplicar automaticamente:
* `acltype=posixacl`
* `xattr=sa`
* `aclinherit=passthrough`

Certifique-se de que o pool ZFS suporta estas propriedades.
