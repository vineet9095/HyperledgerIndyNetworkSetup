#!/usr/bin/env python3
"""
Generate pool and domain genesis files for Indy network
"""

import os
import csv
import json
import time
import argparse
import sys

def read_trustees_csv(csv_file):
    """Read trustees from CSV file"""
    print(f"Reading trustees from: {csv_file}")
    trustees = []
    with open(csv_file, 'r') as f:
        reader = csv.DictReader(f)
        for row in reader:
            trustees.append({
                'name': row['Trustee name'],
                'nym': row['Trustee DID'],
                'verkey': row['Trustee verkey']
            })
    print(f"Found {len(trustees)} trustees")
    return trustees

def read_stewards_csv(csv_file):
    """Read stewards and nodes from CSV file"""
    print(f"Reading stewards from: {csv_file}")
    stewards = []
    nodes = []
    with open(csv_file, 'r') as f:
        reader = csv.DictReader(f)
        for row in reader:
            stewards.append({
                'nym': row['Steward DID'],
                'verkey': row['Steward verkey']
            })
            nodes.append({
                'alias': row['Validator alias'],
                'node_address': row['Node IP address'],
                'node_port': int(row['Node port']),
                'client_address': row['Client IP address'],
                'client_port': int(row['Client port']),
                'verkey': row['Validator verkey'],
                'bls_key': row['Validator BLS key'],
                'bls_pop': row['Validator BLS POP']
            })
    print(f"Found {len(stewards)} stewards and {len(nodes)} nodes")
    return stewards, nodes

def generate_pool_genesis(output_file, nodes):
    """Generate pool_transactions_genesis file"""
    print(f"Generating pool genesis: {output_file}")
    
    os.makedirs(os.path.dirname(output_file), exist_ok=True)
    
    with open(output_file, 'w') as f:
        seq_no = 1
        for node in nodes:
            txn = {
                "data": {
                    "alias": node['alias'],
                    "blskey": node['bls_key'],
                    "client_ip": node['client_address'],
                    "client_port": node['client_port'],
                    "node_ip": node['node_address'],
                    "node_port": node['node_port'],
                    "services": ["VALIDATOR"]
                },
                "type": "0",
                "dest": f"DEST_{node['alias']}",
                "verkey": node['verkey'],
                "txnMetadata": {
                    "seqNo": seq_no,
                    "txnTime": int(time.time())
                }
            }
            f.write(json.dumps(txn) + "\n")
            seq_no += 1
    
    print(f"Created {output_file} with {len(nodes)} node transactions")

def generate_domain_genesis(output_file, trustees, stewards):
    """Generate domain_transactions file"""
    print(f"Generating domain genesis: {output_file}")
    
    os.makedirs(os.path.dirname(output_file), exist_ok=True)
    
    with open(output_file, 'w') as f:
        seq_no = 1
        
        # Trustee transactions
        for trustee in trustees:
            txn = {
                "type": "NYM",
                "dest": trustee['nym'],
                "verkey": trustee['verkey'],
                "role": "TRUSTEE",
                "name": trustee['name'],
                "seqNo": seq_no
            }
            f.write(json.dumps(txn) + "\n")
            seq_no += 1
        
        # Steward transactions (created by first trustee)
        creator = trustees[0]['nym'] if trustees else "TRUSTEE1DID"
        for steward in stewards:
            txn = {
                "type": "NYM", 
                "dest": steward['nym'],
                "verkey": steward['verkey'],
                "role": "STEWARD",
                "creator": creator,
                "seqNo": seq_no
            }
            f.write(json.dumps(txn) + "\n")
            seq_no += 1
    
    print(f"Created {output_file} with {len(trustees) + len(stewards)} domain transactions")

def main():
    parser = argparse.ArgumentParser(description='Generate pool and domain genesis files')
    parser.add_argument('--trustee-csv', type=str, required=True, help='Trustee CSV file path')
    parser.add_argument('--steward-csv', type=str, required=True, help='Steward CSV file path')
    parser.add_argument('--pool-genesis', type=str, required=True, help='Pool genesis output path')
    parser.add_argument('--domain-genesis', type=str, required=True, help='Domain genesis output path')
    
    args = parser.parse_args()
    
    print("=== Genesis Files Generation ===")
    
    try:
        # Read input files
        trustees = read_trustees_csv(args.trustee_csv)
        stewards, nodes = read_stewards_csv(args.steward_csv)
        
        # Generate genesis files
        generate_pool_genesis(args.pool_genesis, nodes)
        generate_domain_genesis(args.domain_genesis, trustees, stewards)
        
        print("Genesis files generation completed successfully!")
        return 0
        
    except Exception as e:
        print(f"Error generating genesis files: {e}")
        return 1

if __name__ == "__main__":
    sys.exit(main())
