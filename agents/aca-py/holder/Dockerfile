# FROM ghcr.io/openwallet-foundation/acapy-agent:py3.12-1.2-lts
FROM ghcr.io/openwallet-foundation/acapy-agent:py3.12-1.3-lts


# ACA-Py Holder Agent Dockerfile

USER root

# Install curl, nano (optional, helpful for debugging)
RUN apt-get update && apt-get install -y curl nano && apt-get clean

# Install postgres support + BBS+ for W3C VC selective disclosure
RUN pip install aries-askar[postgres]
RUN pip install 'aries-cloudagent[bbs]' pyld aiohttp
RUN pip install "python-json-logger>=3.0.0"


# Working directory
WORKDIR /home/indy

# Copy startup script
COPY start.sh /home/indy/start.sh
RUN chmod +x /home/indy/start.sh

# Expose ACA-Py ports:
# 8040 = HTTP inbound
# 8041 = Admin API
EXPOSE 8040 8041

CMD ["bash", "/home/indy/start.sh"]