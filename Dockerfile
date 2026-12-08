FROM alpine:3.25

# Install dependencies
RUN apk add --no-cache \
    bash \
    curl \
    git \
    grep \
    sed \
    docker-cli \
    ca-certificates \
    openssl

# Install Helm
RUN curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash && \
    helm version

# Install kubectl
RUN curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl" && \
    chmod +x kubectl && \
    mv kubectl /usr/local/bin/ && \
    kubectl version --client

# Install yq for manifest processing
RUN curl -sL https://github.com/mikefarah/yq/releases/latest/download/yq_linux_amd64 -o /usr/local/bin/yq && \
    chmod +x /usr/local/bin/yq

# Set working directory
WORKDIR /workspace

# Default command
CMD ["bash"]
