FROM ghcr.io/openwallet-foundation/acapy-agent:py3.12-1.2-lts

# ACA-Py Issuer Agent Dockerfile

USER root

# Install curl, nano (optional, helpful for debugging)
RUN apt-get update && apt-get install -y curl nano && apt-get clean

# IMPORTANT: install postgres support
RUN pip install aries-askar[postgres]

# BBS+ signatures for W3C VC selective disclosure + ZKP
RUN pip install 'aries-cloudagent[bbs]' pyld aiohttp

# Working directory
WORKDIR /home/indy

# Create folder where issuer will temporarily write tails files before upload
RUN mkdir -p /home/indy/tails

# Copy startup script
COPY start.sh /home/indy/start.sh
RUN chmod +x /home/indy/start.sh

# Expose ACA-Py ports:
EXPOSE 8030 8031

CMD ["bash", "/home/indy/start.sh"]
