#!/usr/bin/env bash

# ComfyUI Docker Startup File v1.0.2 by John Aldred
# http://www.johnaldred.com
# http://github.com/kaouthia

set -e

# --- Upgade PIP
pip install --upgrade pip
pip install --upgrade sageattention onnx nvidia-ml-py setuptools wheel

# --- Fix ownership on bind-mounted volumes (host-created dirs often end up root:root) ---
mkdir -p /app/ComfyUI/user /app/ComfyUI/user/default /app/ComfyUI/user/__manager

# --- Force ComfyUI-Manager config (uv off, no file logging, safe DB) ---
# ComfyUI-Manager moved its config location in v0.3.76 / Manager V3.38+:
#   old (legacy):  <USER_DIRECTORY>/default/ComfyUI-Manager/config.ini
#   new:           <USER_DIRECTORY>/__manager/config.ini
# We don't know in advance which one the installed version will read, so we
# write/patch BOTH paths to keep this working across Manager versions.
USER_DIR="/app/ComfyUI/user"

write_manager_config () {
CFG_DIR="$1"
CFG_FILE="$CFG_DIR/config.ini"
DB_PATH="${CFG_DIR}/manager.db"
SQLITE_URL="sqlite:////${DB_PATH}"

mkdir -p "$CFG_DIR"

if [ ! -f "$CFG_FILE" ]; then
echo "↳ Creating ComfyUI-Manager config.ini at $CFG_FILE (uv OFF, no file logging, DB cache)"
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
echo "↳ Updating ComfyUI-Manager config.ini at $CFG_FILE (uv OFF, no file logging, DB cache)"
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
}

write_manager_config "${USER_DIR}/default/ComfyUI-Manager"
write_manager_config "${USER_DIR}/__manager"

mkdir -p /app/ComfyUI/custom_nodes
chown -R "${APPUSER_UID}:${APPUSER_GID}" /app/ComfyUI/user /app/ComfyUI/custom_nodes /app/ComfyUI/output /home/appuser

# Install Matrix & Comfy Manager
gosu "${APPUSER_UID}:${APPUSER_GID}" pip install -U matrix-nio
gosu "${APPUSER_UID}:${APPUSER_GID}" pip install -U comfyui-manager

echo "↳ Launching ComfyUI as UID:GID ${APPUSER_UID}:${APPUSER_GID}"
exec gosu "${APPUSER_UID}:${APPUSER_GID}" "$@"
