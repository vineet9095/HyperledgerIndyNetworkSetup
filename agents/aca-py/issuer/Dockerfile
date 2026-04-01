# FROM ghcr.io/openwallet-foundation/acapy-agent:py3.13-nightly-2026-03-25
FROM ghcr.io/openwallet-foundation/acapy-agent:py3.12-1.3-lts


# ACA-Py Issuer Agent Dockerfile

USER root

# Install curl, nano, git (git needed for pip install from GitHub)
RUN apt-get update && apt-get install -y curl nano git && apt-get clean

# IMPORTANT: install postgres support
RUN pip install aries-askar[postgres]

# BBS+ signatures for W3C VC selective disclosure + ZKP
RUN pip install 'aries-cloudagent[bbs]' pyld aiohttp
RUN pip install "python-json-logger>=3.0.0"

# OID4VCI plugin — OpenID for Verifiable Credential Issuance
# Installed from acapy-plugins repo (not on PyPI), tag 1.3.2.1 matches ACA-Py 1.3 LTS
RUN pip install git+https://github.com/openwallet-foundation/acapy-plugins@1.3.2.1#subdirectory=oid4vc

# Working directory
WORKDIR /home/indy

# Create folder where issuer will temporarily write tails files before upload
RUN mkdir -p /home/indy/tails

# Copy startup script
COPY start.sh /home/indy/start.sh
RUN chmod +x /home/indy/start.sh

# Expose ACA-Py ports + OID4VCI endpoint
EXPOSE 8030 8031 8032

CMD ["bash", "/home/indy/start.sh"]
