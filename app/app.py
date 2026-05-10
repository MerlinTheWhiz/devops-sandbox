from flask import Flask, jsonify
import os
import socket
import time

app = Flask(__name__)
STARTED_AT = int(time.time())


@app.get("/")
def index():
    return jsonify(
        message="Hello from DevOps Sandbox",
        hostname=socket.gethostname(),
        env_id=os.getenv("ENV_ID", "unknown"),
        started_at=STARTED_AT,
    )


@app.get("/health")
def health():
    return jsonify(status="ok", env_id=os.getenv("ENV_ID", "unknown"))


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "8000")))

