# PBS Enterprise NAS Module

Este projeto transforma o Proxmox Backup Server (PBS) em um NAS Enterprise com suporte a **Samba (SMB)**, **Active Directory** e **ZFS**.

## Estrutura do Projeto

*   **`src/` (Rust Backend):**
    *   `api2/config/samba.rs`: API REST para gerenciar shares e join de domínio.
    *   `config/samba.rs`: Lógica de geração dinâmica do `smb.conf`.
    *   `tools/zfs_helper.rs`: Integração com ZFS para aplicar flags de compatibilidade (ACLs).
*   **`www/` (ExtJS Frontend):**
    *   `config/SambaView.js`: Painel principal (Abas).
    *   `config/SambaGlobalView.js`: Configurações globais e AD Join.
    *   `config/AdJoinWindow.js`: Diálogo de Join.

## Guia de Instalação (Deploy Frontend Hotpatch)

Este procedimento instala apenas a interface visual na VM do PBS para validação de UX.

**⚠️ AVISO IMPORTANTE:**
> Este script instala apenas o **Frontend (JavaScript)**. As funcionalidades reais (criar share, join domain) **FALHARÃO** com erro de API 404/500 até que o binário backend (Rust) seja compilado e instalado. Use apenas para visualizar telas e menus.

### 1. Transferir Arquivos
Copie a pasta do projeto para a VM do Proxmox Backup Server (use SCP ou WinSCP):

```bash
scp -r pbs-nas-module root@<IP_DA_VM>:/root/
```

### 2. Executar o Script
Acesse a VM via SSH e execute:

```bash
cd pbs-nas-module
chmod +x deploy_frontend.sh
./deploy_frontend.sh
```

### 3. Testar
1.  Abra o navegador e acesse a interface do PBS (`https://<IP_DA_VM>:8007`).
2.  Faça login.
3.  No menu lateral esquerdo, em **Configuration**, procure pelo novo item **Samba NAS**.
4.  Se não aparecer, force um recarregamento limpo (Ctrl+F5).
