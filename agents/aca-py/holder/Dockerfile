FROM ghcr.io/openwallet-foundation/aries-cloudagent-python:py3.9-indy-1.16.0-0.12-lts

# ACA-Py Holder Agent Dockerfile

USER root

# Install curl, nano (optional, helpful for debugging)
RUN apt-get update && apt-get install -y curl nano && apt-get clean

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