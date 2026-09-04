# ComfyUI Docker Build File v1.0.3 by John Aldred
# https://www.johnaldred.com
# https://github.com/kaouthia

# Use a minimal Python base image (adjust version as needed)
FROM python:3.12-slim-bookworm

# Allow passing in your host UID/GID (defaults 1000:1000)
ARG UID=1000
ENV APPUSER_UID=${UID}

ARG GID=1000
ENV APPUSER_GID=${GID}

# Set path and ENV var for VENV
ARG VENV=/opt/venv/
ENV VENV=${VENV}

# Create VENV
RUN python -m venv ${VENV}

# Install OS deps and create the non-root user
RUN apt-get update \
 && apt-get install -y --no-install-recommends git gosu build-essential\
 && groupadd --gid ${GID} appuser \
 && useradd --uid ${UID} --gid ${GID} --create-home --shell /bin/bash appuser \
 && rm -rf /var/lib/apt/lists/*

# Install Mesa/GL and GLib so OpenCV can load libGL.so.1 for ComfyUI-VideoHelperSuite
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      libgl1 \
      libglx-mesa0 \
      libglib2.0-0 \
      fonts-dejavu-core \
      fontconfig \
 && rm -rf /var/lib/apt/lists/*

# make ~/.local/bin available on the PATH so scripts like tqdm, torchrun, etc. are found
ENV PATH=/opt/venv/bin:/home/appuser/.local/bin:$PATH

# Set the working directory
WORKDIR /app

# Clone the ComfyUI repository (replace URL with the official repo)
RUN git clone https://github.com/comfyanonymous/ComfyUI.git

# Change directory to the ComfyUI folder
WORKDIR /app/ComfyUI

# Install ComfyUI dependencies
RUN $VENV/bin/pip install --no-cache-dir -r requirements.txt

# Ensure the non-root user can write here
RUN chown -R appuser:appuser /app

# Ensure the non-root user can write here
RUN chown -R appuser:appuser $VENV

# Copy and enable the startup script — kept LAST among the "content" steps so that
# editing entrypoint.sh doesn't invalidate the cache for the (slow) apt-get, venv,
# git clone, and pip install layers above it.
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

# Expose the port that ComfyUI will use (change if needed)
EXPOSE 8188

# I saw a warning about this ENV var not being set, so I'm setting it.
ENV COMFYUI_MODEL_PATH=/app/ComfyUI/models

# Run entrypoint first, then start ComfyUI
ENTRYPOINT ["/entrypoint.sh"]
CMD ["sh", "-c", "exec ${VENV}/bin/python /app/ComfyUI/main.py --listen 0.0.0.0 --enable-manager"]
