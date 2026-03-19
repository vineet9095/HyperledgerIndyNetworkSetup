const request = require("supertest");
const { exec } = require("child_process");
const app = require("../../index");

// Mock child_process.exec to avoid running actual shell scripts
jest.mock("child_process", () => ({
  exec: jest.fn(),
}));

describe("POST /api/register-trustee", () => {
  afterEach(() => jest.clearAllMocks());

  test("returns success when script executes successfully", async () => {
    exec.mockImplementation((cmd, callback) => {
      callback(null, "Trustee registered", "");
    });

    const res = await request(app).post("/api/register-trustee").send();

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.message).toBe("Trustee registered successfully");
    expect(res.body.output).toBe("Trustee registered");
  });

  test("returns 500 when script fails", async () => {
    exec.mockImplementation((cmd, callback) => {
      callback(new Error("script failed"), "", "some error");
    });

    const res = await request(app).post("/api/register-trustee").send();

    expect(res.status).toBe(500);
    expect(res.body.success).toBe(false);
    expect(res.body.error).toBe("some error");
  });
});

describe("POST /api/register-endorser", () => {
  afterEach(() => jest.clearAllMocks());

  test("returns 400 when did is missing", async () => {
    const res = await request(app)
      .post("/api/register-endorser")
      .send({ verkey: "abc123" });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
    expect(res.body.message).toMatch(/Both.*required/);
  });

  test("returns 400 when verkey is missing", async () => {
    const res = await request(app)
      .post("/api/register-endorser")
      .send({ did: "abc123" });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
  });

  test("returns 400 when did contains special characters", async () => {
    const res = await request(app)
      .post("/api/register-endorser")
      .send({ did: "abc!@#", verkey: "def456" });

    expect(res.status).toBe(400);
    expect(res.body.message).toMatch(/alphanumeric/);
  });

  test("returns 400 when verkey contains special characters", async () => {
    const res = await request(app)
      .post("/api/register-endorser")
      .send({ did: "abc123", verkey: "def;rm -rf" });

    expect(res.status).toBe(400);
    expect(res.body.message).toMatch(/alphanumeric/);
  });

  test("returns success with valid did and verkey", async () => {
    exec.mockImplementation((cmd, callback) => {
      callback(null, "Endorser registered", "");
    });

    const res = await request(app)
      .post("/api/register-endorser")
      .send({ did: "4HMzbDKGXUpywYdahPha8j", verkey: "2nkiZ3kpGuK8A98Jmojq7Q3wMVFPJXRzTd8MN1brE6wr" });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.message).toBe("Endorser registered successfully");
  });

  test("passes did and verkey to the shell script", async () => {
    exec.mockImplementation((cmd, callback) => {
      callback(null, "ok", "");
    });

    await request(app)
      .post("/api/register-endorser")
      .send({ did: "testDID123", verkey: "testVerkey456" });

    expect(exec).toHaveBeenCalledWith(
      expect.stringContaining('"testDID123" "testVerkey456"'),
      expect.any(Function)
    );
  });

  test("returns 500 when script fails", async () => {
    exec.mockImplementation((cmd, callback) => {
      callback(new Error("failed"), "partial output", "error details");
    });

    const res = await request(app)
      .post("/api/register-endorser")
      .send({ did: "validDID", verkey: "validVerkey" });

    expect(res.status).toBe(500);
    expect(res.body.success).toBe(false);
    expect(res.body.error).toBe("error details");
    expect(res.body.output).toBe("partial output");
  });
});
