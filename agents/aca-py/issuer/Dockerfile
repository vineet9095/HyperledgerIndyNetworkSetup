FROM ghcr.io/openwallet-foundation/aries-cloudagent-python:py3.9-indy-1.16.0-0.12-lts

# ACA-Py Issuer Agent Dockerfile

USER root

# Install curl, nano (optional, helpful for debugging)
RUN apt-get update && apt-get install -y curl nano && apt-get clean

# IMPORTANT: install postgres support
RUN pip install aries-askar[postgres]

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
