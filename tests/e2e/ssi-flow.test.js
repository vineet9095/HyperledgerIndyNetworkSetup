/**
 * E2E Tests for TruSSINet SSI Flow
 *
 * Prerequisites: Docker stack must be running
 *   docker compose up -d
 *   docker compose -f agents/aca-py/issuer/issuer-agent.yml up -d
 *   docker compose -f agents/aca-py/holder/holder-agent.yml up -d
 *   docker compose -f agents/aca-py/verifier/verifier-agent.yml up -d
 *
 * Tests the full credential lifecycle:
 *   1. Health check all agents
 *   2. Create multitenant sub-wallets (Issuer & Holder)
 *   3. Establish connections (Issuer <-> Holder, Verifier <-> Holder)
 *   4. Register schema & credential definition
 *   5. Issue credential to Holder
 *   6. Verify credential via proof request
 */

const axios = require("axios");

const ISSUER_URL = "http://localhost:8031";
const HOLDER_URL = "http://localhost:8041";
const VERIFIER_URL = "http://localhost:8051";
const API_URL = "http://localhost:3000";

// Helper: wait for a condition with polling
async function waitFor(fn, { timeout = 30000, interval = 1000, label = "" } = {}) {
  const start = Date.now();
  while (Date.now() - start < timeout) {
    try {
      const result = await fn();
      if (result) return result;
    } catch (e) {
      // keep polling
    }
    await new Promise((r) => setTimeout(r, interval));
  }
  throw new Error(`Timed out waiting for: ${label || "condition"}`);
}

// Helper: create a sub-wallet (multitenant)
async function createSubWallet(agentUrl, label) {
  const res = await axios.post(`${agentUrl}/multitenancy/wallet`, {
    label,
    wallet_type: "askar",
    wallet_dispatch_type: "default",
    wallet_name: `test_${label}_${Date.now()}`,
    wallet_key: `key_${label}_${Date.now()}`,
  });
  return {
    walletId: res.data.wallet_id,
    token: res.data.token,
  };
}

// Helper: make authenticated request for a tenant
function tenantApi(agentUrl, token) {
  return axios.create({
    baseURL: agentUrl,
    headers: { Authorization: `Bearer ${token}` },
  });
}

// Helper: plain axios instance (no auth, for non-multitenant agents)
function baseApi(agentUrl) {
  return axios.create({ baseURL: agentUrl });
}

// ─── Test Suite ──────────────────────────────────────────────────────────────

describe("E2E: Agent Health Checks", () => {
  test("Issuer agent is reachable", async () => {
    const res = await axios.get(`${ISSUER_URL}/status`);
    expect(res.status).toBe(200);
  });

  test("Holder agent is reachable", async () => {
    const res = await axios.get(`${HOLDER_URL}/status`);
    expect(res.status).toBe(200);
  });

  test("Verifier agent is reachable", async () => {
    const res = await axios.get(`${VERIFIER_URL}/status`);
    expect(res.status).toBe(200);
  });

  test("Express API server is reachable", async () => {
    try {
      await axios.get(`${API_URL}/`);
    } catch (e) {
      // 404 is expected, connection refused is not
      expect(e.response).toBeDefined();
    }
  });
});

describe("E2E: Multitenant Wallet Creation", () => {
  test("can create issuer sub-wallet", async () => {
    const { walletId, token } = await createSubWallet(ISSUER_URL, "issuer");
    expect(walletId).toBeDefined();
    expect(token).toBeDefined();
  });

  test("can create holder sub-wallet", async () => {
    const { walletId, token } = await createSubWallet(HOLDER_URL, "holder");
    expect(walletId).toBeDefined();
    expect(token).toBeDefined();
  });

  test("verifier agent responds (no multitenancy)", async () => {
    const res = await axios.get(`${VERIFIER_URL}/connections`);
    expect(res.status).toBe(200);
    expect(res.data).toHaveProperty("results");
  });
});

describe("E2E: Connection Establishment", () => {
  let issuerApi, holderApi;
  let issuerConnId, holderConnId;

  beforeAll(async () => {
    const issuerWallet = await createSubWallet(ISSUER_URL, "conn_issuer");
    const holderWallet = await createSubWallet(HOLDER_URL, "conn_holder");
    issuerApi = tenantApi(ISSUER_URL, issuerWallet.token);
    holderApi = tenantApi(HOLDER_URL, holderWallet.token);
  });

  test("Issuer creates invitation and Holder accepts it", async () => {
    const res = await issuerApi.post("/connections/create-invitation", {}, {
      params: { auto_accept: true },
    });
    expect(res.data.invitation).toBeDefined();

    const receiveRes = await holderApi.post("/connections/receive-invitation", res.data.invitation, {
      params: { auto_accept: true },
    });
    issuerConnId = res.data.connection_id;
    holderConnId = receiveRes.data.connection_id;

    expect(issuerConnId).toBeTruthy();
    expect(holderConnId).toBeTruthy();
  });

  test("Connection reaches active state", async () => {
    const conn = await waitFor(
      async () => {
        const res = await issuerApi.get(`/connections/${issuerConnId}`);
        if (["active", "response", "completed"].includes(res.data.state)) return res.data;
        return null;
      },
      { label: "Issuer-Holder connection active" }
    );
    expect(["active", "response", "completed"]).toContain(conn.state);
  });

  test("Verifier creates invitation and Holder accepts it", async () => {
    // Verifier has no multitenancy — use base API directly
    const verifierApiBase = baseApi(VERIFIER_URL);

    const res = await verifierApiBase.post("/connections/create-invitation", {}, {
      params: { auto_accept: true },
    });
    expect(res.data.invitation).toBeDefined();

    const receiveRes = await holderApi.post("/connections/receive-invitation", res.data.invitation, {
      params: { auto_accept: true },
    });
    const verifierConnId = res.data.connection_id;
    expect(verifierConnId).toBeTruthy();

    // Wait for active
    const conn = await waitFor(
      async () => {
        const r = await verifierApiBase.get(`/connections/${verifierConnId}`);
        if (["active", "response", "completed"].includes(r.data.state)) return r.data;
        return null;
      },
      { label: "Verifier-Holder connection active" }
    );
    expect(["active", "response", "completed"]).toContain(conn.state);
  });
});

describe("E2E: Full SSI Credential Flow", () => {
  let issuerApi, holderApi;
  const verifierApiBase = baseApi(VERIFIER_URL);
  let issuerDid, issuerVerkey, schemaId, credDefId;
  let issuerHolderConnId, holderIssuerConnId;
  let verifierHolderConnId, holderVerifierConnId;

  beforeAll(async () => {
    // Create sub-wallets for issuer and holder (verifier has no multitenancy)
    const issuerWallet = await createSubWallet(ISSUER_URL, "flow_issuer");
    const holderWallet = await createSubWallet(HOLDER_URL, "flow_holder");

    issuerApi = tenantApi(ISSUER_URL, issuerWallet.token);
    holderApi = tenantApi(HOLDER_URL, holderWallet.token);
  });

  // ── Step 1: Create DID for Issuer ──────────────────────────────────────

  test("Step 1: Issuer creates a local DID", async () => {
    const res = await issuerApi.post("/wallet/did/create", {
      method: "sov",
      options: { key_type: "ed25519" },
    });
    expect(res.data.result).toBeDefined();
    issuerDid = res.data.result.did;
    issuerVerkey = res.data.result.verkey;
    expect(issuerDid).toBeTruthy();
    expect(issuerVerkey).toBeTruthy();
  });

  // ── Step 2: Establish Issuer <-> Holder Connection ─────────────────────

  test("Step 2: Issuer-Holder connection", async () => {
    const res = await issuerApi.post("/connections/create-invitation", {}, {
      params: { auto_accept: true },
    });

    const receiveRes = await holderApi.post("/connections/receive-invitation", res.data.invitation, {
      params: { auto_accept: true },
    });
    issuerHolderConnId = res.data.connection_id;
    holderIssuerConnId = receiveRes.data.connection_id;

    // Wait for active
    const conn = await waitFor(
      async () => {
        const r = await issuerApi.get(`/connections/${issuerHolderConnId}`);
        if (["active", "response", "completed"].includes(r.data.state)) return r.data;
        return null;
      },
      { label: "Issuer-Holder connection active" }
    );
    expect(["active", "response", "completed"]).toContain(conn.state);
  });

  // ── Step 3: Establish Verifier <-> Holder Connection ───────────────────

  test("Step 3: Verifier-Holder connection", async () => {
    const res = await verifierApiBase.post("/connections/create-invitation", {}, {
      params: { auto_accept: true },
    });

    const receiveRes = await holderApi.post("/connections/receive-invitation", res.data.invitation, {
      params: { auto_accept: true },
    });
    verifierHolderConnId = res.data.connection_id;
    holderVerifierConnId = receiveRes.data.connection_id;

    const conn = await waitFor(
      async () => {
        const r = await verifierApiBase.get(`/connections/${verifierHolderConnId}`);
        if (["active", "response", "completed"].includes(r.data.state)) return r.data;
        return null;
      },
      { label: "Verifier-Holder connection active" }
    );
    expect(["active", "response", "completed"]).toContain(conn.state);
  });

  // ── Step 4a: Register Issuer DID as ENDORSER on the ledger ──────────────

  test("Step 4a: Register Issuer DID as ENDORSER via Express API", async () => {
    // Register the DID on the ledger as ENDORSER role
    const registerRes = await axios.post(`${API_URL}/api/register-endorser`, {
      did: issuerDid,
      verkey: issuerVerkey,
    });
    expect(registerRes.data.success).toBe(true);
  });

  test("Step 4b: Set Issuer DID as public DID", async () => {
    const res = await issuerApi.post("/wallet/did/public", null, {
      params: { did: issuerDid },
    });
    expect(res.status).toBe(200);

    // Verify it was set
    const pubRes = await issuerApi.get("/wallet/did/public");
    expect(pubRes.data.result.did).toBe(issuerDid);
  });

  // ── Step 4c: Register Schema ───────────────────────────────────────────

  test("Step 4c: Issuer registers a schema", async () => {
    const res = await issuerApi.post("/schemas", {
      schema_name: `test_schema_${Date.now()}`,
      schema_version: "1.0",
      attributes: ["name", "age", "degree"],
    });

    schemaId = res.data.schema_id || res.data.sent?.schema_id;
    expect(schemaId).toBeTruthy();
  });

  // ── Step 5: Create Credential Definition ───────────────────────────────

  test("Step 5: Issuer creates a credential definition", async () => {
    const res = await issuerApi.post("/credential-definitions", {
      schema_id: schemaId,
      tag: "default",
      support_revocation: false,
    });

    credDefId = res.data.credential_definition_id || res.data.sent?.credential_definition_id;
    expect(credDefId).toBeTruthy();
  }, 60000); // cred def creation writes to the ledger — can take 10-30s

  // ── Step 6: Issue Credential ───────────────────────────────────────────

  test("Step 6: Issuer issues credential to Holder", async () => {
    expect(credDefId).toBeTruthy(); // guard: Step 5 must have succeeded
    const res = await issuerApi.post("/issue-credential/send", {
      connection_id: issuerHolderConnId,
      cred_def_id: credDefId,
      credential_proposal: {
        "@type": "issue-credential/1.0/credential-preview",
        attributes: [
          { name: "name", value: "Vineet Sen" },
          { name: "age", value: "25" },
          { name: "degree", value: "B.Tech" },
        ],
      },
      auto_issue: true,
    });

    expect(res.data.credential_exchange_id).toBeTruthy();

    // Wait for holder to receive and store credential
    await waitFor(
      async () => {
        const records = await holderApi.get("/credentials");
        return records.data.results && records.data.results.length > 0
          ? records.data.results
          : null;
      },
      { timeout: 30000, label: "Holder receives credential" }
    );
  });

  // ── Step 7: Proof Request & Verification ───────────────────────────────

  test("Step 7: Verifier requests and verifies proof from Holder", async () => {
    expect(credDefId).toBeTruthy(); // guard: Step 5 must have succeeded

    // Verifier sends proof request to Holder
    const proofRes = await verifierApiBase.post("/present-proof/send-request", {
      connection_id: verifierHolderConnId,
      proof_request: {
        name: "test-proof",
        version: "1.0",
        requested_attributes: {
          attr_name: {
            name: "name",
            restrictions: [{ cred_def_id: credDefId }],
          },
          attr_degree: {
            name: "degree",
            restrictions: [{ cred_def_id: credDefId }],
          },
        },
        requested_predicates: {
          pred_age: {
            name: "age",
            p_type: ">=",
            p_value: 18,
            restrictions: [{ cred_def_id: credDefId }],
          },
        },
      },
    });

    const presExId = proofRes.data.presentation_exchange_id;
    expect(presExId).toBeTruthy();

    // Holder may not auto-present — wait for the request, then present manually
    const holderPresRecord = await waitFor(
      async () => {
        const res = await holderApi.get("/present-proof/records");
        const record = res.data.results.find(
          (r) => r.state === "request_received"
        );
        return record || null;
      },
      { timeout: 30000, label: "Holder receives proof request" }
    );

    // Fetch matching credentials for each referent in the proof request
    const credsRes = await holderApi.get(
      `/present-proof/records/${holderPresRecord.presentation_exchange_id}/credentials`
    );
    const matchingCreds = credsRes.data;

    // Build the presentation: map each requested attribute/predicate to a credential
    const requestedAttributes = {};
    const requestedPredicates = {};

    for (const [referent] of Object.entries(
      holderPresRecord.presentation_request.requested_attributes
    )) {
      const match = matchingCreds.find((c) =>
        c.presentation_referents.includes(referent)
      );
      requestedAttributes[referent] = {
        cred_id: match.cred_info.referent,
        revealed: true,
      };
    }

    for (const [referent] of Object.entries(
      holderPresRecord.presentation_request.requested_predicates
    )) {
      const match = matchingCreds.find((c) =>
        c.presentation_referents.includes(referent)
      );
      requestedPredicates[referent] = {
        cred_id: match.cred_info.referent,
      };
    }

    // Holder sends the presentation
    await holderApi.post(
      `/present-proof/records/${holderPresRecord.presentation_exchange_id}/send-presentation`,
      {
        requested_attributes: requestedAttributes,
        requested_predicates: requestedPredicates,
        self_attested_attributes: {},
      }
    );

    // Wait for Verifier to receive the presentation
    await waitFor(
      async () => {
        const res = await verifierApiBase.get(`/present-proof/records/${presExId}`);
        if (res.data.state === "presentation_received") return res.data;
        return null;
      },
      { timeout: 30000, interval: 2000, label: "Verifier receives presentation" }
    );

    // Explicitly trigger verification on the verifier
    const verifyRes = await verifierApiBase.post(
      `/present-proof/records/${presExId}/verify-presentation`
    );
    // ACA-Py 0.12.x may return state "deleted" after successful verification
    expect(["verified", "deleted"]).toContain(verifyRes.data.state);
    expect(verifyRes.data.verified).toBe("true");
  });
});
