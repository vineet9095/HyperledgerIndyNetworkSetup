const express = require("express");
const { exec } = require("child_process");
const path = require("path");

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

const PORT = process.env.PORT || 3000;

if (require.main === module) {
  app.listen(PORT, () => {
    console.log(`TruSSINet API server running on port ${PORT}`);
  });
}

module.exports = app;
