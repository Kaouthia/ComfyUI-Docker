#!/usr/bin/env bash

# ComfyUI Docker Startup File v1.0.2 by John Aldred
# http://www.johnaldred.com
# http://github.com/kaouthia

set -e

# --- Upgade PIP
pip install --upgrade pip
pip install --upgrade sageattention onnx nvidia-ml-py setuptools wheel

# --- Fix ownership on bind-mounted volumes (host-created dirs often end up root:root) ---
mkdir -p /app/ComfyUI/user /app/ComfyUI/user/default

# --- Force ComfyUI-Manager config (uv off, no file logging, safe DB) ---
CFG_DIR="/app/ComfyUI/user/default/ComfyUI-Manager"
CFG_FILE="$CFG_DIR/config.ini"
DB_DIR="$CFG_DIR"
DB_PATH="${DB_DIR}/manager.db"
SQLITE_URL="sqlite:////${DB_PATH}"

mkdir -p "$CFG_DIR"

if [ ! -f "$CFG_FILE" ]; then
echo "↳ Creating ComfyUI-Manager config.ini (uv OFF, no file logging, DB cache)"
cat > "$CFG_FILE" <<EOF
[default]
use_uv = False
file_logging = False
db_mode = cache
database_url = ${SQLITE_URL}
security_level = normal
network_mode = personal_cloud
EOF
else
echo "↳ Updating ComfyUI-Manager config.ini (uv OFF, no file logging, DB cache)"
grep -q '^use_uv' "$CFG_FILE" \
    && sed -i 's/^use_uv.*/use_uv = False/' "$CFG_FILE" \
|| printf '\nuse_uv = False\n' >> "$CFG_FILE"

grep -q '^file_logging' "$CFG_FILE" \
    && sed -i 's/^file_logging.*/file_logging = False/' "$CFG_FILE" \
|| printf '\nfile_logging = False\n' >> "$CFG_FILE"
sed -i '/^log_path[[:space:]=]/d' "$CFG_FILE" || true

grep -q '^db_mode' "$CFG_FILE" \
    && sed -i 's/^db_mode.*/db_mode = cache/' "$CFG_FILE" \
|| printf '\ndb_mode = cache\n' >> "$CFG_FILE"

grep -q '^database_url' "$CFG_FILE" \
    && sed -i "s|^database_url.*|database_url = ${SQLITE_URL}|" "$CFG_FILE" \
|| printf "database_url = ${SQLITE_URL}\n" >> "$CFG_FILE"

grep -q '^security_level' "$CFG_FILE" \
    && sed -i 's/^security_level.*/security_level = normal/' "$CFG_FILE" \
|| printf '\nsecurity_level = normal\n' >> "$CFG_FILE"
 
grep -q '^network_mode' "$CFG_FILE" \
    && sed -i 's/^network_mode.*/network_mode = personal_cloud/' "$CFG_FILE" \
|| printf '\nnetwork_mode = personal_cloud\n' >> "$CFG_FILE"
fi

# --- Prepare custom nodes ---
CN_DIR=/app/ComfyUI/custom_nodes
INIT_MARKER="$CN_DIR/.custom_nodes_initialized"

declare -A REPOS=(
  ["ComfyUI_essentials"]="https://github.com/cubiq/ComfyUI_essentials.git"
  ["ComfyUI-Crystools"]="https://github.com/crystian/ComfyUI-Crystools.git"
  ["rgthree-comfy"]="https://github.com/rgthree/rgthree-comfy.git"
  ["ComfyUI-KJNodes"]="https://github.com/kijai/ComfyUI-KJNodes.git"
  ["ComfyUI_UltimateSDUpscale"]="https://github.com/ssitu/ComfyUI_UltimateSDUpscale.git"
  ["ComfyUI-GGUF"]="https://github.com/city96/ComfyUI-GGUF.git"
)

if [ ! -f "$INIT_MARKER" ]; then
echo "↳ First run: cloning default custom_nodes…"
mkdir -p "$CN_DIR"
# $CN_DIR was just created by root — hand it to appuser BEFORE any gosu-appuser
# write (git clone below) touches it, or those clones fail with Permission denied.
chown -R "${APPUSER_UID}:${APPUSER_GID}" "$CN_DIR"
for name in "${!REPOS[@]}"; do
url="${REPOS[$name]}"
target="$CN_DIR/$name"
if [ -d "$target" ]; then
echo "  ↳ $name already exists, skipping clone"
else
echo "  ↳ Cloning $name"
gosu "${APPUSER_UID}:${APPUSER_GID}" git clone --depth 1 "$url" "$target"
fi
done

touch "$INIT_MARKER"
chown "${APPUSER_UID}:${APPUSER_GID}" "$INIT_MARKER"
else
echo "↳ Custom nodes already initialized, skipping default clone."
fi

# Always (re)install dependencies for whatever is actually in custom_nodes —
# covers nodes added later via ComfyUI-Manager or manual clone. No --upgrade:
# this only fills in what's MISSING, so it can't silently bump torch/nccl/cublas
# versions out from under a working install on a routine restart.
echo "↳ Checking custom_nodes dependencies…"
for dir in "$CN_DIR"/*/; do
req="$dir/requirements.txt"
if [ -f "$req" ]; then
echo "  ↳ pip install -r $req"
gosu "${APPUSER_UID}:${APPUSER_GID}" "$VENV/bin/python" -m pip install --no-cache-dir -r "$req"
fi
done

chown -R "${APPUSER_UID}:${APPUSER_GID}" "$CN_DIR"
chown -R "${APPUSER_UID}:${APPUSER_GID}" "$CFG_DIR"
chown -R "${APPUSER_UID}:${APPUSER_GID}" /app/ComfyUI/user /app/ComfyUI/custom_nodes /app/ComfyUI/output /home/appuser

# Install Comfy Manager
gosu "${APPUSER_UID}:${APPUSER_GID}" pip install -U comfyui-manager

echo "↳ Launching ComfyUI as UID:GID ${APPUSER_UID}:${APPUSER_GID}"
exec gosu "${APPUSER_UID}:${APPUSER_GID}" "$@"
