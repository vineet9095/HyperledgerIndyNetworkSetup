const express = require("express");
const { exec } = require("child_process");
const path = require("path");
const axios = require("axios");
const crypto = require("crypto");

const ISSUER_ADMIN   = process.env.ISSUER_ADMIN_URL   || "http://localhost:8031";
const HOLDER_ADMIN   = process.env.HOLDER_ADMIN_URL   || "http://localhost:8041";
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
  const data   = err?.response?.data   || { message: err.message };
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

const PORT = process.env.PORT || 3000;

if (require.main === module) {
  app.listen(PORT, () => {
    console.log(`TruSSINet API server running on port ${PORT}`);
  });
}

module.exports = app;
