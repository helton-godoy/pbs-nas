# Constituição do Projeto: PBS Enterprise NAS Module
## Arquitetura
1. Nativismo Proxmox: Todo código deve ser Rust ou ExtJS padrão.
2. Configuração Declarativa: O smb.conf é gerado automaticamente.
## ZFS & Storage
1. Supremacia ZFS: Shares apenas em datasets com xattr=sa e posixacl.
## Samba
1. VFS Stack: fruit, streams_xattr, acl_xattr.
2. IDMAP: Backend 'rid' para o domínio, 'tdb' para default.
