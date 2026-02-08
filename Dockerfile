FROM debian:bookworm

ARG HOST_UID=501
ARG HOST_GID=20
ENV USER=claude
ENV DEBIAN_FRONTEND=noninteractive

# Install system deps + Chromium (native arm64) + Xvfb + VNC
RUN apt-get update && apt-get install -y --no-install-recommends \
    chromium xvfb xdotool x11vnc novnc websockify \
    curl ca-certificates gnupg git nano mc \
    python3 procps nodejs \
    && rm -rf /var/lib/apt/lists/*

# Create user matching host UID/GID
RUN groupadd -o -g ${HOST_GID} $USER 2>/dev/null || true \
    && useradd -o -u ${HOST_UID} -g ${HOST_GID} -m -s /bin/bash $USER

USER $USER
WORKDIR /home/$USER

# Install Claude Code
RUN curl -fsSL https://claude.ai/install.sh | bash
ENV PATH="/home/$USER/.local/bin:${PATH}"

# Skip onboarding
RUN echo '{"hasCompletedOnboarding":true,"theme":"dark"}' > ~/.claude.json

# NMH wrapper script (NMH manifest only takes a path, no args)
RUN echo '#!/bin/sh' > ~/chrome-native-host.sh \
    && echo 'exec "$HOME/.local/bin/claude" --chrome-native-host' >> ~/chrome-native-host.sh \
    && chmod +x ~/chrome-native-host.sh

# Pre-create chromium data dir so Docker volume inherits correct ownership
RUN mkdir -p ~/.config/chromium

COPY --chown=$USER entrypoint.sh ./
RUN chmod +x ./entrypoint.sh

ENTRYPOINT ["./entrypoint.sh"]
CMD ["bash"]