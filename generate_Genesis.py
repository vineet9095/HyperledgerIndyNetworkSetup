import json
import time

def generate_genesis_file():
    nodes = [
        {
            "alias": "node1",
            "blskey": "2fxWL6bQujjXexiaL3NW4dK1SkmkyFtX4Bf98Ug6nWVz9pdpGwE45bzpNxnEg828XsJowKNyHcSDLPC6heHZqzUAAqUyR58Z8jAkxm1yzpJfEayv79pTD5WGfA1vogEvqc7yJJG735gH6BPusZMHc9qR3x3rhBLBK7FupxobPbqppmL",
            "blskey_pop": "RLRqxNDpRHrvXA96oAK3eouHQJxqnL2ATYinMo1McDAW9hs7DygnoaSaxVEqE4LsxhigvQmErZzuje9BxKD18LR1KR2cMv17muRqdSJS83EYvAaoMZVi1nFzQcRc8z9tQP7heyZaztSZ8HPHhfXaVzsMUerHtxBPFiL13hZ588qhqq",
            "dest": "GrE28d37gFqLshqw2YKPCY5g4X362kgaQ7FUYPpSAFJL",
            "client_ip": "172.50.0.11",
            "client_port": 9801,
            "node_ip": "172.50.0.11",
            "node_port": 9701
        },
        {
            "alias": "node2", 
            "blskey": "Dh5h6hs1s1sFTfDS6BTATM8Q6vf2WgodNq1HS2H3KbVrBWH6PSw1sUge87q5VGpmpZgMKBQGRzN8D1AW7mExjpo1tgr11NZFF3vnbAhy4H3au4YAKFHV6pGG8KAUmtyeKSKM9mtxJaqEj61AYdkziTdzEbuLZ2c9PL5jcHc73KgJzR",
            "blskey_pop": "QvVvQ6gUTnfHzvauF5khzF7Dqub26WyASGnNekLeWTe5jw2RAtono8NRi4gjpv88iwjSTt2KWPzk1GBiaQJi3z1BvbZBoBGpWzHhzXFhHZP2pcrYsygMCFGLMpmguPgTTuYkc2sAstZLfcWESFenNWvPAA5fvAUASvkBWbC85tUJo9",
            "dest": "F2FuR4ugHuNY6bekHUUGkqWLzybzVj5UhDE6SDoqHkiJ",
            "client_ip": "172.50.0.12",
            "client_port": 9802,
            "node_ip": "172.50.0.12", 
            "node_port": 9702
        },
        {
            "alias": "node3",
            "blskey": "32RoJ9uG1eTQxkLHidADo3PAX5AwFGsg1otbDz6b19jv25xQkP9FjzwHPvVpNfhJpeABPS5mKWHkELHVhcDj3rYvGXdAUrX85i2KpEBk54dTEtYhuhMcM2LiCYrEMzFujzmqo9fTUjWt3ABCUH3wxXs7cbrQt1V8bzGXdCGiHDJuFCN",
            "blskey_pop": "QuiJ71Ye2MMCkf6hJJwt8qiDkxKpqcLjuwynKdB4phdCytrJr36zUqDnrAYAykB4s3GuJzXM3Trk8y4geydYBJjEDk6ueSPfzfzJnAU5pQiDbBnVaZvakgDD16CWhSVJ9Hf8DTFPadH3CYfUqhoqBQZzHSyJjBzpfsTXJVFwDiDrMd",
            "dest": "7gFXqgCfzWxRgi1PxgmYNzKp4A3GgzyrycMeDEVdmY9c", 
            "client_ip": "172.50.0.13",
            "client_port": 9803,
            "node_ip": "172.50.0.13",
            "node_port": 9703
        },
        {
            "alias": "node4",
            "blskey": "zfJQZpDzhj4EHUF4WmqmjNJnFoXXF4cvYL9uNE6Xd664k2CYftC55pdVSZyScpdX5LQkCbTuDEf1NoJW25BjeqSKbeRe3u4DWe9kqoJiTaMdCksdCtgCC2Pesxmeyo2Sg86hWrGwizqRLkitJS9ZeQ2z29TYEAGHPFns1A2G423FL7",
            "blskey_pop": "Qpa2P4wonyTjqqbgTfgvBG9VChps236v25CRSVfNEYsXYtZVh3ahR1P6D1hpFjVdUyR8yJikoWGLUbBCqXZVX9yaRRBNSdEYEDW4PN6eD7UcapyEPPTLY2JBhvHZPSzmhrNAZJsTk6zDCFsyathGsBDLHE96oT9i2RdEsvvttGdCWs",
            "dest": "8jVQLoWKSPDi5vSUjcsgNoWQrtDQQdUPkZ9ExNmqCLNJ",
            "client_ip": "172.50.0.14",
            "client_port": 9804,
            "node_ip": "172.50.0.14",
            "node_port": 9704
        },
        {
            "alias": "node5",
            "blskey": "2RdajPq6rCidK5gQbMzSJo1NfBMYiS3e44GxjTqZUk3RhBdtF28qEABHRo4MgHS2hwekoLWRTza9XiGEMRCompeujWpX85MPt87WdbTMysXZfb7J1ZXUEMrtE5aZahfx6p2YdhZdrArFvTmFWdojaD2V5SuvuaQL4G92anZ1yteay3R",
            "blskey_pop": "RbGAR89T5bg6Bg66Xg1fy5NjVarmvr8Q7XAmEPCA6arPvcfcDwLiEftD2cCVoEnrRSPLhgf3Cn9n81gdgMCbSBEhKuWW3njXkPFE1jvP67bU1d2jb6gw5BxyxsF9qg1Hvz6pr181u7s1WZBmGXinLoKaFhb6jptHghHvtqEuTgoqXM",
            "dest": "8r8dpv2eRvTLtv1J7YhBqeLmfmK88cowVsQHsbgG8WL7",
            "client_ip": "172.50.0.15",
            "client_port": 9805,
            "node_ip": "172.50.0.15",
            "node_port": 9705
        },
        {
            "alias": "node6",
            "blskey": "zi65fRHZjK2R8wdJfDzeWVgcf9imXUsMSEY64LQ4HyhDMsSn3Br1vhnwXHE7NyGjxVnwx4FGPqxpzY8HrQ2PnrL9tu4uD34rjgPEnFXnsGAp8aF68R4CcfsmUXfuU51hogE7dZCvaF9GPou86EWrTKpW5ow3ifq16Swpn5nKMXHTKj",
            "blskey_pop": "QocoFNfnfbFxLobP9DeUgH2gDPc3FjB44JpfnHo9RosCDubw6AJeRj84avhBKpFqxuVQMpyXwPZ5uPVGfdadsjywrLsfABoeBw1JAvDckzAjaKDvhu1K7LX8zpzaQewWmt8VcWovyiaDJDDSdJQycvfQxzWk5G93iP26zwAriq7wYK",
            "dest": "Caz2RtsyRLRAU5wNhjhUjA4ZnwZZahhwZR3ULpGs5wx",
            "client_ip": "172.50.0.16",
            "client_port": 9806,
            "node_ip": "172.50.0.16",
            "node_port": 9706
        },
        {
            "alias": "node7",
            "blskey": "oApJaiaS9tKPGxb7svdDWvRSKYKFE8mFJVQyEQsRRqUMDeFQwLqRgrtxNfCtYrunCjzFmaMjFDnSy8a5n1ZCpp3TGH8oXJ8s4i7H9Yiy5hz2uPc3ManS9HiTvQE3TcBfxkuXswmR3Esy9Qi7LUjCuWGoi7fkwB3wATcLMJ5AuYr8mB",
            "blskey_pop": "QqURauAZ5zhjW9yVMtGxTLLDfnAxAhavzmuSUmMosmVZLSkcYEcywHHaxi7axkpRJmsg4kmeZk1tzC4zUQrRDLc7FgcfCuTN15ub3JkynAh29x76nr7KxeHWLwMZVMyzMc5fiUfxWk2RbChitZmbbzqTVQSpjodh8TJgZX4b5p9ap7",
            "dest": "3bef5Pr1nfEBMVQkvmWXumefcG8KcCrhrNw7aqwsVHdZ",
            "client_ip": "172.50.0.17",
            "client_port": 9807,
            "node_ip": "172.50.0.17",
            "node_port": 9707
        }
    ]
    
    genesis_transactions = []
    current_time = int(time.time())
    
    for i, node in enumerate(nodes, 1):
        transaction = {
            "reqSignature": {},
            "txn": {
                "data": {
                    "data": {
                        "alias": node["alias"],
                        "blskey": node["blskey"],
                        "blskey_pop": node["blskey_pop"],
                        "client_ip": node["client_ip"],
                        "client_port": node["client_port"],
                        "node_ip": node["node_ip"],
                        "node_port": node["node_port"],
                        "services": ["VALIDATOR"]
                    },
                    "dest": node["dest"]
                },
                "metadata": {
                    "from": node["dest"],
                    "reqId": current_time * 1000000 + i,
                    "seqNo": i,
                    "txnTime": current_time
                },
                "protocolVersion": 2,
                "type": "0"
            },
            "txnMetadata": {
                "seqNo": i,
                "txnTime": current_time
            },
            "ver": "1"
        }
        genesis_transactions.append(transaction)
    
    return genesis_transactions

# Generate and save the genesis file
genesis_data = generate_genesis_file()
with open('./data/genesis/indy7/pool_transactions_genesis', 'w') as f:
    for transaction in genesis_data:
        f.write(json.dumps(transaction) + '\n')

print("Genesis file generated successfully!")