TruSSI Indy Network Setup

Developed by: Vineet Sen
Date: November 2025
Role: Designed, implemented, configured, and debugged the complete custom Indy network, including ACA-Py issuer setup, CLI operations, genesis workflow, and related components.

Project Setup

To start the project:

Run the following script to generate the network file (docker-compose.yml):

scripts/common/04_generate_compose.sh


Start the network:

scripts/common/05_start_network.sh

Stopping and Restarting the Network

To stop the network:

./network.sh down


To start the network again:

./network.sh up


Also ensure Docker is running before starting the network.

Fixing Tails Server Error

If you encounter a tails server error, follow these steps:

Tails Server Setup
git clone https://github.com/bcgov/indy-tails-server.git
cd indy-tails-server
docker build -t local-tails-server -f docker/Dockerfile.tails-server .


Check logs:

docker logs tails-server


Fix permission issues:

docker compose down
sudo chown -R 1000:1000 ~/Desktop/indy2/TruSSINet/data
sudo chmod -R 755 ~/Desktop/indy2/TruSSINet/data

Starting and Stopping Agents
Start / Stop All Agents
docker compose -f docker-compose.yml up --build
docker compose -f docker-compose.yml up -d
docker compose -f docker-compose.yml down

Issuer Agent
docker compose -f issuer-agent.yml up --build
docker compose -f issuer-agent.yml down

Holder Agent
docker compose -f holder-agent.yml up --build
docker compose -f holder-agent.yml down

Verifier Agent
docker compose -f verifier-agent.yml up --build
docker compose -f verifier-agent.yml down

View Agent Logs
docker logs -f issuer_agent
docker logs -f holder_agent
docker logs -f verifier_agent


Note: The holder agent supports multitenancy, but the issuer agent does not.

Indy CLI Workflow

Once everything is running properly, follow these steps.

1. Open Indy CLI inside the container
docker exec -it indy_cli indy-cli


You are now inside the Indy CLI shell.

2. Create Pool
pool create mycustompool gen_txn_file=/var/lib/indy/genesis/indy7/pool_transactions_genesis

3. Connect Pool
pool connect mycustompool

4. Create Wallet
wallet create mywallet key=123

5. Open Wallet
wallet open mywallet key=123

6. List Wallets
wallet list

7. Import DID
did import /var/lib/indy/genesis/indy7/trustee_dids.json

8. Use DID
did use GrE28d37gFqLshqw2YKPCY5g4X362kgaQ7FUYPpSAFJL

9. Add Trustee NYM Transaction
ledger nym did=GrE28d37gFqLshqw2YKPCY5g4X362kgaQ7FUYPpSAFJL verkey=CYM1dgJMTcrk27xs3fRzwjUDBviMnKapuwYuRnWai7jU role=TRUSTEE


Initially, one node enrolls itself into the network with the Trustee role.

To avoid performing these steps manually, you can run the following script:

./run_indy_cli.sh


This script automatically registers one node with the Trustee role.

Register Issuer DID (Endorser / Steward)

Go to the ACA-Py issuer API and call the Create DID API.

The response will provide a DID and verkey.

Use the Trustee DID and submit a ledger NYM transaction.

First select the Trustee DID:

did use GrE28d37gFqLshqw2YKPCY5g4X362kgaQ7FUYPpSAFJL


Then submit NYM:

ledger nym did=7WjHtc2pA6B9QfY7uJgM2Q verkey=7uWYnpy9B8dYkV9sFTg7C3bwhhZ4YkFvQK3G8iYmzbkA role=STEWARD


The role can be ENDORSE, STEWARD, or another required role.

The remaining flow is available in the API collections you provided. Import the collections and execute them step-by-step.

Summary

This setup covers:

Custom Indy network setup

Genesis workflow

Trustee registration

ACA-Py issuer DID creation

Ledger role assignment (Trustee / Steward / Endorser)

Agent orchestration and debugging