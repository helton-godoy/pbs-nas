# Proxmox Web Simulator (Project IDX Edition)

Este projeto simula o ambiente frontend do Proxmox Backup Server para permitir o desenvolvimento e teste da interface Web (ExtJS) sem a necessidade de um backend Rust compilado.

Ideal para ambientes como Google Project IDX ou VS Code Codespaces.

## Instalação

Abra o terminal e execute:

```bash
npm install
```

Isso instalará o `express`, `cors` e `body-parser`.

## Como Rodar

```bash
npm start
```

O servidor iniciará em `http://0.0.0.0:3000`.

## Acessando o Simulador

1.  **Project IDX:** Clique na notificação "Application is running on port 3000" -> "Preview".
2.  **Rede Local:** Descubra o IP da sua máquina (`ip addr`) e acesse `http://<SEU_IP>:3000` do seu navegador.

## O Que Está Simulado?

*   **API Mockada:**
    *   `GET /api2/json/config/samba`: Lista shares (inclui dados mockados de ZFS e ACL).
    *   `POST /api2/json/config/samba/join`: Simula o join no AD com delay de 2.5s.
*   **Framework Shim (`proxmox-mocks.js`):**
    *   Simula `Ext.define`, `Ext.create`.
    *   Renderiza `TabPanel`, `GridPanel`, `Window` e `InputPanel` usando HTML/CSS puro.
    *   Simula `Proxmox.Utils.API2Request` usando `fetch`.

## Arquivos Principais

*   `mock_server.js`: Lógica do backend Node.js.
*   `www/proxmox-mocks.js`: O motor de renderização fake.
*   `www/index.html`: Entry point.
*   `www/config/*.js`: O código real da aplicação PBS-NAS (mesmo código que vai para produção).
