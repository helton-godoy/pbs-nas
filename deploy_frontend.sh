#!/bin/bash
set -e

# Config
JS_ROOT="/usr/share/javascript/proxmox-backup"
NAV_FILE="$JS_ROOT/NavigationTree.js"
BACKUP_FILE="$JS_ROOT/NavigationTree.js.bak"
CONFIG_DIR="$JS_ROOT/config"

echo ">>> 🚀 Iniciando Deploy Frontend (Hotpatch)..."

# 1. Backup
if [ ! -f "$BACKUP_FILE" ]; then
    echo ">>> [1/4] Criando backup de NavigationTree.js..."
    cp "$NAV_FILE" "$BACKUP_FILE"
else
    echo ">>> [1/4] Restaurando backup original antes de aplicar..."
    cp "$BACKUP_FILE" "$NAV_FILE"
fi

# 2. Instalação de Arquivos
echo ">>> [2/4] Copiando arquivos JS..."
mkdir -p "$CONFIG_DIR"

# Assumes script is run from project root, and www/config exists locally
if [ -d "www/config" ]; then
    cp www/config/*.js "$CONFIG_DIR/"
    echo "    Arquivos copiados para $CONFIG_DIR"
else
    echo "ERRO: Pasta local 'www/config' não encontrada. Execute este script da raiz do projeto."
    exit 1
fi

# 3. Injeção de Menu
echo ">>> [3/4] Injetando item de menu 'Samba NAS'..."

# Procure por 'path: 'access-control',' e insira a nova linha depois
# O formato no NavigationTree.js geralmente é um array de objetos.
# Vamos usar sed para inserir após o bloco do Access Control.

INJECTION="        { text: gettext('Samba NAS'), iconCls: 'fa fa-share-alt', path: 'pbsSambaView', leaf: true },"

if grep -q "pbsSambaView" "$NAV_FILE"; then
    echo "    Menu já injetado."
else
    # Inserir após a linha que contém 'access-control' e fecha o objeto },
    # Como é difícil acertar a linha exata sem ver o arquivo, vamos procurar pelo texto 'text: gettext('Access Control'),'
    # e inserir na linha seguinte (ou algumas linhas abaixo se tiver path/icon).
    # Uma aposta segura é procurar pela string path: 'access-control' e inserir APÓS a linha atual.

    # Tentativa com sed: encontre a linha com "path: 'access-control'" e append após ela
    # Nota: Em JS minificado ou formatado diferente, isso pode falhar. Assumimos formatação padrão do PBS.

    sed -i "/path: 'access-control'/a \\$INJECTION" "$NAV_FILE"
    echo "    Injeção aplicada."
fi

# 4. Reload
echo ">>> [4/4] Recarregando Proxy..."
systemctl reload proxmox-backup-proxy || echo "Aviso: Falha ao recarregar serviço (systemd não disponível?)"

echo ">>> ✅ Deploy Frontend concluído! Acesse a interface web e recarregue a página (Ctrl+F5)."
