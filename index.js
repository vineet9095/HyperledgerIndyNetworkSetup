const express = require("express");
const { exec } = require("child_process");
const path = require("path");
const axios = require("axios");
const crypto = require("crypto");

const ISSUER_ADMIN = process.env.ISSUER_ADMIN_URL || "http://localhost:8031";
const HOLDER_ADMIN = process.env.HOLDER_ADMIN_URL || "http://localhost:8041";
const VERIFIER_ADMIN = process.env.VERIFIER_ADMIN_URL || "http://localhost:8051";

const app = express();
app.use(express.json());

const SCRIPTS_DIR = __dirname;

// POST /api/register-trustee
// Executes register_trusty.sh (no parameters needed)
app.post("/api/register-trustee", (req, res) => {
  const scriptPath = path.join(SCRIPTS_DIR, "register_trusty.sh");

  exec(`bash "${scriptPath}"`, (error, stdout, stderr) => {
    if (error) {
      return res.status(500).json({
        success: false,
        message: "Failed to execute register_trusty.sh",
        error: stderr || error.message,
        output: stdout,
      });
    }

    res.json({
      success: true,
      message: "Trustee registered successfully",
      output: stdout,
    });
  });
});

// POST /api/register-endorser
// Body: { "did": "<DID>", "verkey": "<VERKEY>" }
app.post("/api/register-endorser", (req, res) => {
  const { did, verkey } = req.body;

  if (!did || !verkey) {
    return res.status(400).json({
      success: false,
      message: "Both 'did' and 'verkey' are required in the request body",
    });
  }

  // Validate DID and verkey contain only alphanumeric characters
  const alphanumeric = /^[a-zA-Z0-9]+$/;
  if (!alphanumeric.test(did) || !alphanumeric.test(verkey)) {
    return res.status(400).json({
      success: false,
      message: "DID and verkey must contain only alphanumeric characters",
    });
  }

  const scriptPath = path.join(SCRIPTS_DIR, "register_endorser.sh");

  exec(`bash "${scriptPath}" "${did}" "${verkey}"`, (error, stdout, stderr) => {
    if (error) {
      return res.status(500).json({
        success: false,
        message: "Failed to execute register_endorser.sh",
        error: stderr || error.message,
        output: stdout,
      });
    }

    res.json({
      success: true,
      message: "Endorser registered successfully",
      output: stdout,
    });
  });
});

// ── Helper ────────────────────────────────────────────────────────────────────
function acapyError(res, err, context) {
  const status = err?.response?.status || 500;
  const data = err?.response?.data || { message: err.message };
  return res.status(status).json({ success: false, context, error: data });
}

// ── W3C / BBS+ Routes ─────────────────────────────────────────────────────────

// POST /api/w3c/create-did-key-bbs
// Creates a did:key with Bls12381G2Key2020 in the issuer wallet (no ledger write needed)
// Body: { issuerToken }
app.post("/api/w3c/create-did-key-bbs", async (req, res) => {
  const { issuerToken } = req.body;
  if (!issuerToken) {
    return res.status(400).json({ success: false, message: "issuerToken required" });
  }
  try {
    const r = await axios.post(
      `${ISSUER_ADMIN}/wallet/did/create`,
      { method: "key", options: { key_type: "bls12381g2" } },
      { headers: { Authorization: `Bearer ${issuerToken}` } }
    );
    return res.json({ success: true, result: r.data.result });
  } catch (err) {
    return acapyError(res, err, "create-did-key-bbs");
  }
});

// Inline JSON-LD contexts — avoids pyld remote fetch failures inside Docker
const OB3_INLINE_CONTEXT = {
  name: "https://schema.org/name",
  description: "https://schema.org/description",
  email: "https://schema.org/email",
  OpenBadgeCredential: "https://purl.imsglobal.org/spec/ob/v3p0#OpenBadgeCredential",
  AchievementSubject: "https://purl.imsglobal.org/spec/ob/v3p0#AchievementSubject",
  Achievement: "https://purl.imsglobal.org/spec/ob/v3p0#Achievement",
  achievement: "https://purl.imsglobal.org/spec/ob/v3p0#achievement",
  achievementType: "https://purl.imsglobal.org/spec/ob/v3p0#achievementType",
  criteria: "https://purl.imsglobal.org/spec/ob/v3p0#criteria",
  narrative: "https://purl.imsglobal.org/spec/ob/v3p0#narrative",
  Profile: "https://purl.imsglobal.org/spec/ob/v3p0#Profile",
};

const CLR2_INLINE_CONTEXT = {
  name: "https://schema.org/name",
  description: "https://schema.org/description",
  ClrCredential: "https://purl.imsglobal.org/spec/clr/v2p0#ClrCredential",
  ClrSubject: "https://purl.imsglobal.org/spec/clr/v2p0#ClrSubject",
  Profile: "https://purl.imsglobal.org/spec/clr/v2p0#Profile",
  AchievementSubject: "https://purl.imsglobal.org/spec/clr/v2p0#AchievementSubject",
  Achievement: "https://purl.imsglobal.org/spec/clr/v2p0#Achievement",
  achievement: "https://purl.imsglobal.org/spec/clr/v2p0#achievement",
  achievementType: "https://purl.imsglobal.org/spec/clr/v2p0#achievementType",
  studentId: "https://purl.imsglobal.org/spec/clr/v2p0#studentId",
  programName: "https://purl.imsglobal.org/spec/clr/v2p0#programName",
  gpa: "https://purl.imsglobal.org/spec/clr/v2p0#gpa",
  achievements: "https://purl.imsglobal.org/spec/clr/v2p0#achievements",
};

const LER_INLINE_CONTEXT = {
  name: "https://schema.org/name",
  description: "https://schema.org/description",
  email: "https://schema.org/email",
  givenName: "https://schema.org/givenName",
  familyName: "https://schema.org/familyName",
  LearningAndEmploymentRecord: "https://schema.org/LearningAndEmploymentRecord",
  educationHistory: "https://schema.org/educationHistory",
  employmentHistory: "https://schema.org/employmentHistory",
  skills: "https://schema.org/skills",
  degreeType: "https://schema.org/degreeType",
  fieldOfStudy: "https://schema.org/fieldOfStudy",
  institutionName: "https://schema.org/institutionName",
  startDate: "https://schema.org/startDate",
  endDate: "https://schema.org/endDate",
  jobTitle: "https://schema.org/jobTitle",
  employerName: "https://schema.org/employerName",
  Profile: "https://schema.org/Profile",
};

// POST /api/w3c/issue-ob3
// Issues an Open Badges 3.0 W3C VC using issue-credential-2.0 + BbsBlsSignature2020
// Body: { issuerToken, connectionId, issuerDid, achievementName, achievementDescription, recipientName }
app.post("/api/w3c/issue-ob3", async (req, res) => {
  const { issuerToken, connectionId, issuerDid, achievementName, achievementDescription, recipientName } = req.body;
  if (!issuerToken || !connectionId || !issuerDid || !achievementName) {
    return res.status(400).json({ success: false, message: "issuerToken, connectionId, issuerDid, achievementName required" });
  }
  const payload = {
    connection_id: connectionId,
    filter: {
      ld_proof: {
        credential: {
          "@context": [
            "https://www.w3.org/2018/credentials/v1",
            "https://w3id.org/security/bbs/v1",
            OB3_INLINE_CONTEXT
          ],
          type: ["VerifiableCredential", "OpenBadgeCredential"],
          issuer: issuerDid,
          issuanceDate: new Date().toISOString(),
          credentialSubject: {
            type: ["AchievementSubject"],
            name: recipientName || "Credential Holder",
            achievement: {
              type: ["Achievement"],
              name: achievementName,
              description: achievementDescription || "",
              achievementType: "Degree",
              criteria: { narrative: "Awarded upon successful completion." }
            }
          }
        },
        options: { proofType: "BbsBlsSignature2020" }
      }
    }
  };
  try {
    const r = await axios.post(`${ISSUER_ADMIN}/issue-credential-2.0/send`, payload, {
      headers: { Authorization: `Bearer ${issuerToken}` }
    });
    return res.json({ success: true, credentialExchangeId: r.data.cred_ex_id, state: r.data.state });
  } catch (err) {
    return acapyError(res, err, "issue-ob3");
  }
});

// POST /api/w3c/issue-clr2
// Issues a CLR 2.0 W3C VC using issue-credential/2.0 + BbsBlsSignature2020
// Body: { issuerToken, connectionId, issuerDid, studentName, studentId, programName, gpa, courses[] }
app.post("/api/w3c/issue-clr2", async (req, res) => {
  const { issuerToken, connectionId, issuerDid, studentName, studentId, programName, gpa, courses = [] } = req.body;
  if (!issuerToken || !connectionId || !issuerDid || !studentName) {
    return res.status(400).json({ success: false, message: "issuerToken, connectionId, issuerDid, studentName required" });
  }
  const achievements = courses.map((c) => ({
    type: ["AchievementSubject"],
    achievement: {
      type: ["Achievement"],
      name: c.name,
      achievementType: "Course",
      description: c.description || ""
    }
  }));
  const payload = {
    connection_id: connectionId,
    filter: {
      ld_proof: {
        credential: {
          "@context": [
            "https://www.w3.org/2018/credentials/v1",
            "https://w3id.org/security/bbs/v1",
            CLR2_INLINE_CONTEXT
          ],
          type: ["VerifiableCredential", "ClrCredential"],
          issuer: issuerDid,
          issuanceDate: new Date().toISOString(),
          credentialSubject: {
            type: ["ClrSubject"],
            name: studentName,
            studentId: studentId || "",
            programName: programName || "",
            gpa: gpa || "",
            achievements
          }
        },
        options: { proofType: "BbsBlsSignature2020" }
      }
    }
  };
  try {
    const r = await axios.post(`${ISSUER_ADMIN}/issue-credential-2.0/send`, payload, {
      headers: { Authorization: `Bearer ${issuerToken}` }
    });
    return res.json({ success: true, credentialExchangeId: r.data.cred_ex_id, state: r.data.state });
  } catch (err) {
    return acapyError(res, err, "issue-clr2");
  }
});

// POST /api/w3c/issue-ler
// Issues a Learning and Employment Record VC using issue-credential/2.0 + BbsBlsSignature2020
// Body: { issuerToken, connectionId, issuerDid, givenName, familyName, email,
//         educationHistory[], employmentHistory[], skills[] }
app.post("/api/w3c/issue-ler", async (req, res) => {
  const {
    issuerToken, connectionId, issuerDid,
    givenName, familyName, email,
    educationHistory = [], employmentHistory = [], skills = []
  } = req.body;
  if (!issuerToken || !connectionId || !issuerDid || !givenName || !familyName) {
    return res.status(400).json({ success: false, message: "issuerToken, connectionId, issuerDid, givenName, familyName required" });
  }
  // Strip null/undefined values from nested objects — pyld drops attributes with null
  const stripNulls = (obj) => JSON.parse(JSON.stringify(obj, (_, v) => (v === null || v === undefined) ? undefined : v));
  const payload = {
    connection_id: connectionId,
    filter: {
      ld_proof: {
        credential: {
          "@context": [
            "https://www.w3.org/2018/credentials/v1",
            "https://w3id.org/security/bbs/v1",
            LER_INLINE_CONTEXT
          ],
          type: ["VerifiableCredential", "LearningAndEmploymentRecord"],
          issuer: issuerDid,
          issuanceDate: new Date().toISOString(),
          credentialSubject: stripNulls({
            givenName, familyName,
            email: email || "",
            educationHistory,
            employmentHistory,
            skills
          })
        },
        options: { proofType: "BbsBlsSignature2020" }
      }
    }
  };
  try {
    const r = await axios.post(`${ISSUER_ADMIN}/issue-credential-2.0/send`, payload, {
      headers: { Authorization: `Bearer ${issuerToken}` }
    });
    return res.json({ success: true, credentialExchangeId: r.data.cred_ex_id, state: r.data.state });
  } catch (err) {
    return acapyError(res, err, "issue-ler");
  }
});

// GET /api/w3c/credentials
// Lists W3C LD credentials stored in the holder wallet
// Query: holderToken (for multitenant)
app.get("/api/w3c/credentials", async (req, res) => {
  const { holderToken } = req.query;
  const headers = holderToken ? { Authorization: `Bearer ${holderToken}` } : {};
  try {
    const r = await axios.post(`${HOLDER_ADMIN}/credentials/w3c`, {}, { headers });
    return res.json({ success: true, results: r.data.results });
  } catch (err) {
    return acapyError(res, err, "list-w3c-credentials");
  }
});

// POST /api/w3c/request-vp
// Sends a present-proof/2.0 DIF Presentation Exchange request to the holder.
// Triggers BbsBlsSignatureProof2020 selective disclosure.
// Body: { connectionId, credentialType, revealFields[], challengeId }
app.post("/api/w3c/request-vp", async (req, res) => {
  const {
    connectionId,
    credentialType = "OpenBadgeCredential",
    revealFields = ["$.credentialSubject.name", "$.credentialSubject.achievement.name"],
    challengeId
  } = req.body;
  if (!connectionId) {
    return res.status(400).json({ success: false, message: "connectionId required" });
  }
  const challenge = challengeId || crypto.randomUUID();
  const fields = revealFields.map((path, i) => ({ id: `field_${i}`, path: [path] }));
  const payload = {
    connection_id: connectionId,
    presentation_request: {
      dif: {
        options: { challenge, domain: "trussinet.local" },
        presentation_definition: {
          id: crypto.randomUUID(),
          format: { ldp_vp: { proof_type: ["BbsBlsSignature2020"] } },
          input_descriptors: [{
            id: "vc_descriptor",
            name: credentialType,
            purpose: "Verify credential attributes",
            schema: [{
              uri: "https://www.w3.org/2018/credentials#VerifiableCredential"
            }],
            constraints: {
              limit_disclosure: "required",
              fields: [
                { id: "type_check", path: ["$.type"], filter: { type: "array", contains: { const: credentialType } } },
                ...fields
              ]
            }
          }]
        }
      }
    }
  };
  try {
    const r = await axios.post(`${VERIFIER_ADMIN}/present-proof-2.0/send-request`, payload);
    return res.json({ success: true, presentationExchangeId: r.data.pres_ex_id, challenge, state: r.data.state });
  } catch (err) {
    return acapyError(res, err, "request-vp");
  }
});

// GET /api/w3c/verify-vp/:presExId
// Checks and verifies a W3C VP on the verifier agent
app.get("/api/w3c/verify-vp/:presExId", async (req, res) => {
  const { presExId } = req.params;
  try {
    const statusRes = await axios.get(`${VERIFIER_ADMIN}/present-proof-2.0/records/${presExId}`);
    const record = statusRes.data;
    if (record.state === "presentation_received") {
      const verifyRes = await axios.post(
        `${VERIFIER_ADMIN}/present-proof-2.0/records/${presExId}/verify-presentation`
      );
      return res.json({ success: true, verified: verifyRes.data.verified, state: verifyRes.data.state });
    }
    return res.json({ success: true, verified: record.verified, state: record.state });
  } catch (err) {
    return acapyError(res, err, "verify-vp");
  }
});

// ── OID4VCI Routes ──────────────────────────────────────────────────────────

// GET /.well-known/openid-credential-issuer — OID4VCI Issuer Metadata
app.get("/.well-known/openid-credential-issuer", (req, res) => {
  res.json({
    credential_issuer: process.env.OID4VCI_PUBLIC_URL || "http://localhost:3000",
    credential_endpoint: `${process.env.OID4VCI_PUBLIC_URL || "http://localhost:3000"}/api/oid4vci/credential`,
    credentials_supported: [
      {
        format: "ldp_vc",
        id: "OpenBadgeCredential",
        types: ["VerifiableCredential", "OpenBadgeCredential"],
        cryptographic_binding_methods_supported: ["did:key"],
        credential_signing_alg_values_supported: ["BbsBlsSignature2020"],
        display: [{ name: "Open Badge 3.0", locale: "en" }],
      },
      {
        format: "ldp_vc",
        id: "ClrCredential",
        types: ["VerifiableCredential", "ClrCredential"],
        cryptographic_binding_methods_supported: ["did:key"],
        credential_signing_alg_values_supported: ["BbsBlsSignature2020"],
        display: [{ name: "CLR 2.0 - Comprehensive Learner Record", locale: "en" }],
      },
      {
        format: "ldp_vc",
        id: "LearningAndEmploymentRecord",
        types: ["VerifiableCredential", "LearningAndEmploymentRecord"],
        cryptographic_binding_methods_supported: ["did:key"],
        credential_signing_alg_values_supported: ["BbsBlsSignature2020"],
        display: [{ name: "Learning & Employment Record", locale: "en" }],
      },
    ],
  });
});

// In-memory store for credential offers (production: use Redis/DB)
const oid4vciOffers = new Map();

// POST /api/oid4vci/create-offer — Create a credential offer URI
// Body: { issuerToken, issuerDid, credentialType, credentialData }
app.post("/api/oid4vci/create-offer", async (req, res) => {
  const { issuerToken, issuerDid, credentialType = "OpenBadgeCredential", credentialData = {} } = req.body;
  if (!issuerToken || !issuerDid) {
    return res.status(400).json({ success: false, message: "issuerToken, issuerDid required" });
  }
  const offerId = crypto.randomUUID();
  const preAuthorizedCode = crypto.randomBytes(32).toString("hex");

  oid4vciOffers.set(offerId, {
    issuerToken,
    issuerDid,
    credentialType,
    credentialData,
    preAuthorizedCode,
    createdAt: Date.now(),
    claimed: false,
  });

  const publicUrl = process.env.OID4VCI_PUBLIC_URL || "http://localhost:3000";
  const offerUri = `openid-credential-offer://?credential_issuer=${encodeURIComponent(publicUrl)}&credential_type=${credentialType}&pre-authorized_code=${preAuthorizedCode}`;

  return res.json({
    success: true,
    offerId,
    offerUri,
    preAuthorizedCode,
  });
});

// POST /api/oid4vci/token — Exchange pre-authorized code for access token
// Body: { grant_type: "urn:ietf:params:oauth:grant-type:pre-authorized_code", "pre-authorized_code": "..." }
app.post("/api/oid4vci/token", (req, res) => {
  const code = req.body["pre-authorized_code"];
  if (!code) {
    return res.status(400).json({ error: "invalid_request", error_description: "pre-authorized_code required" });
  }
  let matchedOffer = null;
  for (const [id, offer] of oid4vciOffers) {
    if (offer.preAuthorizedCode === code && !offer.claimed) {
      matchedOffer = { id, ...offer };
      break;
    }
  }
  if (!matchedOffer) {
    return res.status(400).json({ error: "invalid_grant", error_description: "Invalid or expired pre-authorized code" });
  }
  const accessToken = crypto.randomBytes(32).toString("hex");
  // Store access token mapping
  oid4vciOffers.get(matchedOffer.id).accessToken = accessToken;

  return res.json({
    access_token: accessToken,
    token_type: "Bearer",
    expires_in: 3600,
    c_nonce: crypto.randomUUID(),
  });
});

// POST /api/oid4vci/credential — Issue credential to OID4VCI wallet
// Header: Authorization: Bearer <access_token>
// Body: { format, type, proof (optional DID binding) }
app.post("/api/oid4vci/credential", async (req, res) => {
  const authHeader = req.headers.authorization;
  if (!authHeader || !authHeader.startsWith("Bearer ")) {
    return res.status(401).json({ error: "invalid_token" });
  }
  const accessToken = authHeader.slice(7);

  let matchedOffer = null;
  for (const [id, offer] of oid4vciOffers) {
    if (offer.accessToken === accessToken) {
      matchedOffer = { id, ...offer };
      break;
    }
  }
  if (!matchedOffer) {
    return res.status(401).json({ error: "invalid_token", error_description: "Token not found or expired" });
  }

  const { credentialType, credentialData, issuerDid, issuerToken } = matchedOffer;

  // Build W3C credential based on type
  let credential;
  if (credentialType === "OpenBadgeCredential") {
    credential = {
      "@context": ["https://www.w3.org/2018/credentials/v1", "https://w3id.org/security/bbs/v1", OB3_INLINE_CONTEXT],
      type: ["VerifiableCredential", "OpenBadgeCredential"],
      issuer: issuerDid,
      issuanceDate: new Date().toISOString(),
      credentialSubject: {
        type: ["AchievementSubject"],
        name: credentialData.recipientName || "Credential Holder",
        achievement: {
          type: ["Achievement"],
          name: credentialData.achievementName || "Achievement",
          description: credentialData.achievementDescription || "",
          achievementType: "Degree",
          criteria: { narrative: "Awarded upon successful completion." },
        },
      },
    };
  } else if (credentialType === "ClrCredential") {
    credential = {
      "@context": ["https://www.w3.org/2018/credentials/v1", "https://w3id.org/security/bbs/v1", CLR2_INLINE_CONTEXT],
      type: ["VerifiableCredential", "ClrCredential"],
      issuer: issuerDid,
      issuanceDate: new Date().toISOString(),
      credentialSubject: {
        type: ["ClrSubject"],
        name: credentialData.studentName || "",
        studentId: credentialData.studentId || "",
        programName: credentialData.programName || "",
        gpa: credentialData.gpa || "",
        achievements: [],
      },
    };
  } else {
    credential = {
      "@context": ["https://www.w3.org/2018/credentials/v1", "https://w3id.org/security/bbs/v1", LER_INLINE_CONTEXT],
      type: ["VerifiableCredential", "LearningAndEmploymentRecord"],
      issuer: issuerDid,
      issuanceDate: new Date().toISOString(),
      credentialSubject: {
        givenName: credentialData.givenName || "",
        familyName: credentialData.familyName || "",
        email: credentialData.email || "",
      },
    };
  }

  // Sign via ACA-Py /vc/credentials/issue — directly returns BBS+ signed VC
  try {
    const issueRes = await axios.post(
      `${ISSUER_ADMIN}/vc/credentials/issue`,
      { credential, options: { proofType: "BbsBlsSignature2020" } },
      { headers: { Authorization: `Bearer ${issuerToken}` } }
    );
    oid4vciOffers.get(matchedOffer.id).claimed = true;

    return res.json({
      format: "ldp_vc",
      credential: issueRes.data.verifiableCredential,
    });
  } catch (err) {
    return acapyError(res, err, "oid4vci-credential");
  }
});

// ── OID4VP Routes ───────────────────────────────────────────────────────────

// In-memory store for OID4VP sessions
const oid4vpSessions = new Map();

// POST /api/oid4vp/create-request — Verifier creates authorization request
// Body: { credentialType, revealFields[], redirectUri, nonce }
app.post("/api/oid4vp/create-request", (req, res) => {
  const {
    credentialType = "OpenBadgeCredential",
    revealFields = ["$.credentialSubject.name"],
    redirectUri,
    nonce,
  } = req.body;

  const sessionId = crypto.randomUUID();
  const challenge = nonce || crypto.randomUUID();
  const publicUrl = process.env.OID4VP_PUBLIC_URL || process.env.OID4VCI_PUBLIC_URL || "http://localhost:3000";
  const responseUri = `${publicUrl}/api/oid4vp/response/${sessionId}`;

  const fields = revealFields.map((path, i) => ({ id: `field_${i}`, path: [path] }));

  const presentationDefinition = {
    id: crypto.randomUUID(),
    format: { ldp_vp: { proof_type: ["BbsBlsSignature2020"] } },
    input_descriptors: [{
      id: "vc_descriptor",
      name: credentialType,
      purpose: "Verify credential attributes",
      schema: [{ uri: "https://www.w3.org/2018/credentials#VerifiableCredential" }],
      constraints: {
        limit_disclosure: "required",
        fields: [
          { id: "type_check", path: ["$.type"], filter: { type: "array", contains: { const: credentialType } } },
          ...fields,
        ],
      },
    }],
  };

  oid4vpSessions.set(sessionId, {
    presentationDefinition,
    challenge,
    redirectUri: redirectUri || null,
    state: "request_created",
    vpToken: null,
    createdAt: Date.now(),
  });

  // Build openid4vp:// URI
  const authRequest = `openid4vp://?response_uri=${encodeURIComponent(responseUri)}&presentation_definition=${encodeURIComponent(JSON.stringify(presentationDefinition))}&nonce=${challenge}&response_type=vp_token&response_mode=direct_post`;

  return res.json({
    success: true,
    sessionId,
    authRequestUri: authRequest,
    presentationDefinition,
    challenge,
    responseUri,
  });
});

// POST /api/oid4vp/response/:sessionId — Wallet posts VP token here
app.post("/api/oid4vp/response/:sessionId", async (req, res) => {
  const { sessionId } = req.params;
  const session = oid4vpSessions.get(sessionId);
  if (!session) {
    return res.status(404).json({ error: "session_not_found" });
  }
  if (session.state !== "request_created") {
    return res.status(400).json({ error: "session_already_used" });
  }

  const vpToken = req.body.vp_token;
  if (!vpToken) {
    return res.status(400).json({ error: "invalid_request", error_description: "vp_token required" });
  }

  // Store VP token and verify via ACA-Py
  session.vpToken = vpToken;
  session.state = "response_received";

  try {
    const vp = typeof vpToken === "string" ? JSON.parse(vpToken) : vpToken;
    // Verify each VC inside the VP individually via /vc/credentials/verify
    const vcs = vp.verifiableCredential || [];
    let allVerified = vcs.length > 0;
    for (const vc of vcs) {
      const verifyRes = await axios.post(`${VERIFIER_ADMIN}/vc/credentials/verify`, {
        verifiableCredential: vc,
      });
      if (!verifyRes.data.verified) {
        allVerified = false;
        break;
      }
    }
    session.verified = allVerified;
    session.state = allVerified ? "verified" : "verification_failed";
  } catch (err) {
    session.verified = false;
    session.state = "verification_failed";
    session.verifyError = err?.response?.data || err.message;
  }

  oid4vpSessions.set(sessionId, session);

  if (session.redirectUri) {
    return res.redirect(`${session.redirectUri}?session_id=${sessionId}&verified=${session.verified}`);
  }
  return res.json({ success: true, verified: session.verified, state: session.state });
});

// GET /api/oid4vp/status/:sessionId — Check VP verification status
app.get("/api/oid4vp/status/:sessionId", (req, res) => {
  const session = oid4vpSessions.get(req.params.sessionId);
  if (!session) {
    return res.status(404).json({ error: "session_not_found" });
  }
  return res.json({
    success: true,
    state: session.state,
    verified: session.verified || false,
  });
});

// ── CHAPI Routes ────────────────────────────────────────────────────────────

// Serve CHAPI demo frontend
app.use("/chapi", express.static(path.join(__dirname, "public", "chapi")));

// POST /api/chapi/wrap-vc — Wrap a stored W3C VC into a WebCredential-compatible format
// Body: { holderToken, recordId }
app.post("/api/chapi/wrap-vc", async (req, res) => {
  const { holderToken, recordId } = req.body;
  if (!holderToken || !recordId) {
    return res.status(400).json({ success: false, message: "holderToken, recordId required" });
  }
  try {
    const headers = { Authorization: `Bearer ${holderToken}` };
    const r = await axios.get(`${HOLDER_ADMIN}/credentials/w3c/${recordId}`, { headers });
    const vc = r.data;
    // Return in WebCredential-compatible envelope
    return res.json({
      success: true,
      webCredential: {
        type: "VerifiableCredential",
        dataType: "VerifiableCredential",
        data: vc.cred_value || vc,
      },
    });
  } catch (err) {
    return acapyError(res, err, "chapi-wrap-vc");
  }
});

// POST /api/chapi/verify — Verify a VP received via CHAPI
// Body: { verifiablePresentation }
app.post("/api/chapi/verify", async (req, res) => {
  const { verifiablePresentation } = req.body;
  if (!verifiablePresentation) {
    return res.status(400).json({ success: false, message: "verifiablePresentation required" });
  }
  try {
    const verifyRes = await axios.post(`${VERIFIER_ADMIN}/jsonld/verify`, {
      doc: verifiablePresentation,
    });
    return res.json({
      success: true,
      verified: verifyRes.data.valid === true,
    });
  } catch (err) {
    return acapyError(res, err, "chapi-verify");
  }
});

const PORT = process.env.PORT || 3000;

if (require.main === module) {
  app.listen(PORT, () => {
    console.log(`TruSSINet API server running on port ${PORT}`);
  });
}

module.exports = app;
