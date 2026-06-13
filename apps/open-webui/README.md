# Open WebUI

Open WebUI is a ChatGPT-style web interface for local LLMs and APIs. This deployment integrates with the local Ollama instance running in the cluster.

## Configuration

The deployment includes:
- Open WebUI web interface (port 8080)
- Persistent storage for user data and configurations
- Integration with Ollama for LLM inference
- TLS ingress via Traefik at chat.gaiadev

## Prerequisites

- Ollama service running at `ollama:11434` in the cluster
- NFS storage configured at 192.168.0.99:/mnt/vol1/nfs/open-webui-data
- Traefik ingress controller configured

## Environment Variables

- `OLLAMA_BASE_URLS`: Base URL for Ollama API (set to http://ollama:11434)
- `OPENAI_API_KEY`: Dummy key for compatibility

## Storage

- **Data Volume**: 50Gi - stores user configurations, chat history, and model metadata
