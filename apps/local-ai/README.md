# LocalAI Vulkan Setup - Server Rebuild Instructions


## Directories

- [assets](./assets) branding customizations
- [models](./models) model definitions

## Hardware
- AMD RX 5700 XT GPU
- Ubuntu 24.04 LTS (or compatible)

## Simplified Process

```text
LOCAL-AI VULKAN CHECKLIST

INSTALL (one-time):
  sudo apt install libvulkan1 mesa-vulkan-drivers libdrm2 libdrm-amdgpu1
  sudo reboot

VERIFY:
  lsmod | grep amdgpu          # Driver loaded?
  ls -la /dev/dri/             # card1 and renderD128 exist?

DOCKER:
  -v /usr/lib/x86_64-linux-gnu/libvulkan.so.1:...
  -v /usr/lib/x86_64-linux-gnu/libvulkan_radeon.so:...
  -v /usr/lib/x86_64-linux-gnu/libdrm.so.2:...
  -v /usr/lib/x86_64-linux-gnu/libdrm_amdgpu.so.1:...
  -v /usr/share/vulkan:/usr/share/vulkan:ro
  --device /dev/dri

K3S:
  See deployment YAML with hostPath volumes
```

## Step 1: Install Required Packages

```bash
# Update package lists
sudo apt update

# Install AMDGPU kernel driver (essential)
sudo apt install -y linux-modules-extra-$(uname -r)

# Install Vulkan runtime libraries (essential)
sudo apt install -y \
  libvulkan1 \
  mesa-vulkan-drivers \
  libdrm2 \
  libdrm-amdgpu1

# Reboot to load amdgpu kernel module
sudo reboot
```

## Step 2: Verify GPU Detection

```bash
# Check kernel driver is loaded
lsmod | grep amdgpu
# Expected: amdgpu should appear

# Verify VRAM detected
ls -la /dev/dri/
# Expected: card1 and renderD128 exist

# Check group memberships exist
cat /etc/group | grep -E '^video|^render'
# Expected: video:x:44: and render:x:109:
```

## Step 3: Add Your User to GPU Groups (optional, for host testing)

```bash
sudo usermod -aG video $USER
sudo usermod -aG render $USER
# Log out and back in for groups to take effect
```

## Step 4: Test Vulkan (optional, for verification)

```bash
# Install only if you want to test
sudo apt install -y vulkan-tools

# Test GPU detection
vulkaninfo | grep -A5 "Device Type:"
# Expected: Should show "AMD Radeon RX 5700/5700 XT"

# Then remove the testing tool
sudo apt remove vulkan-tools
```

## Step 5: Docker/Container Setup

For Docker with GPU passthrough, mount these libraries:

```bash
docker run --rm -it \
  --device /dev/dri \
  -v /usr/lib/x86_64-linux-gnu/libvulkan.so.1:/usr/lib/x86_64-linux-gnu/libvulkan.so.1:ro \
  -v /usr/lib/x86_64-linux-gnu/libvulkan_radeon.so:/usr/lib/x86_64-linux-gnu/libvulkan_radeon.so:ro \
  -v /usr/lib/x86_64-linux-gnu/libdrm.so.2:/usr/lib/x86_64-linux-gnu/libdrm.so.2:ro \
  -v /usr/lib/x86_64-linux-gnu/libdrm_amdgpu.so.1:/usr/lib/x86_64-linux-gnu/libdrm_amdgpu.so.1:ro \
  -v /usr/share/vulkan:/usr/share/vulkan:ro \
  -p 8080:8080 \
  -v $PWD/models:/models \
  localai/localai:master-1783294932-2ccc67b-gpu-vulkan
```

## Step 6: For k3s Deployments

Use the Kubernetes YAML with hostPath volume mounts (see deployment spec).

## Troubleshooting Checklist

- [ ] `/dev/dri/card1` exists? → Check amdgpu driver loaded with `lsmod | grep amdgpu`
- [ ] `/dev/dri/renderD128` exists? → Check device permissions with `ls -la /dev/dri/`
- [ ] Container can see GPU? → Check library mounts are correct
- [ ] Vulkan ICD file present? → `ls /usr/share/vulkan/icd.d/radeon_icd.json`
- [ ] Library files exist? → `ls -la /usr/lib/x86_64-linux-gnu/libvulkan*.so*`

## Key File Paths to Verify After Rebuild

```bash
/dev/dri/card1                                         # GPU device node
/dev/dri/renderD128                                    # Render node
/usr/lib/x86_64-linux-gnu/libvulkan.so.1              # Vulkan loader
/usr/lib/x86_64-linux-gnu/libvulkan_radeon.so         # AMD Vulkan driver
/usr/lib/x86_64-linux-gnu/libdrm.so.2                 # DRM library
/usr/lib/x86_64-linux-gnu/libdrm_amdgpu.so.1          # AMD DRM support
/usr/share/vulkan/icd.d/radeon_icd.json               # Vulkan ICD manifest
```

## Minimal Package List (apt-get install)

```bash
sudo apt install -y \
  linux-modules-extra-$(uname -r) \
  libvulkan1 \
  mesa-vulkan-drivers \
  libdrm2 \
  libdrm-amdgpu1
```

That's it. Nothing else needed for runtime.
