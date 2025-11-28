#!/usr/bin/env python3
"""
Generate trustee and steward CSV files for Indy network
"""

import os
import csv
import argparse
import sys

def generate_trustee_csv(output_file, num_trustees=1):
    """Generate trustee CSV file with default trustees"""
    print(f"Generating trustee CSV: {output_file}")
    
    trustees = []
    for i in range(1, num_trustees + 1):
        trustees.append({
            'Trustee name': f'Trustee{i}',
            'Trustee DID': f'TRUSTEE{i}DID',
            'Trustee verkey': f'TRUSTEE{i}VERKEY'
        })
    
    os.makedirs(os.path.dirname(output_file), exist_ok=True)
    
    with open(output_file, 'w', newline='') as f:
        writer = csv.DictWriter(f, fieldnames=['Trustee name', 'Trustee DID', 'Trustee verkey'])
        writer.writeheader()
        writer.writerows(trustees)
    
    print(f"Created {output_file} with {len(trustees)} trustees")
    return trustees

def generate_steward_csv(output_file, num_nodes, base_subnet, start_ip):
    """Generate steward CSV file with node configuration"""
    print(f"Generating steward CSV: {output_file}")
    
    stewards = []
    for i in range(1, num_nodes + 1):
        ip = f"{base_subnet}{start_ip + i - 1}"
        stewards.append({
            'Steward DID': f'STEWARD{i}DID',
            'Steward verkey': f'STEWARD{i}VERKEY',
            'Validator alias': f'node{i}',
            'Node IP address': ip,
            'Node port': str(9700 + i),
            'Client IP address': ip,
            'Client port': str(9800 + i),
            'Validator verkey': f'VERKEY{i}',
            'Validator BLS key': f'BLSKEY{i}',
            'Validator BLS POP': f'BLSPOP{i}'
        })
    
    os.makedirs(os.path.dirname(output_file), exist_ok=True)
    
    with open(output_file, 'w', newline='') as f:
        fieldnames = [
            'Steward DID', 'Steward verkey', 'Validator alias', 'Node IP address',
            'Node port', 'Client IP address', 'Client port', 'Validator verkey',
            'Validator BLS key', 'Validator BLS POP'
        ]
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(stewards)
    
    print(f"Created {output_file} with {len(stewards)} stewards/nodes")
    return stewards

def main():
    parser = argparse.ArgumentParser(description='Generate trustee and steward CSV files')
    parser.add_argument('--num-nodes', type=int, required=True, help='Number of nodes')
    parser.add_argument('--trustee-csv', type=str, required=True, help='Trustee CSV output path')
    parser.add_argument('--steward-csv', type=str, required=True, help='Steward CSV output path')
    parser.add_argument('--base-subnet', type=str, required=True, help='Base subnet for node IPs')
    parser.add_argument('--start-ip', type=int, required=True, help='Starting IP address')
    
    args = parser.parse_args()
    
    print("=== CSV Generation ===")
    print(f"Nodes: {args.num_nodes}")
    print(f"Subnet: {args.base_subnet}")
    print(f"Start IP: {args.start_ip}")
    
    try:
        # Generate trustee CSV
        trustees = generate_trustee_csv(args.trustee_csv)
        
        # Generate steward CSV
        stewards = generate_steward_csv(
            args.steward_csv, 
            args.num_nodes, 
            args.base_subnet, 
            args.start_ip
        )
        
        print("CSV generation completed successfully!")
        return 0
        
    except Exception as e:
        print(f"Error generating CSV files: {e}")
        return 1

if __name__ == "__main__":
    sys.exit(main())
