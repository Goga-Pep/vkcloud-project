import json
import os
import socket
from pathlib import Path
import pymysql
from flask import jsonify
from app import app

def connect():
    settings = json.loads((Path(os.environ["CREDENTIALS_DIRECTORY"]) / "db.json").read_text())
    return pymysql.connect(**settings, connect_timeout=3, read_timeout=3)

@app.get("/health")
def health():
    try:
        with connect() as db:
            with db.cursor() as cursor:
                cursor.execute("SELECT 1")
                cursor.fetchone()
        return jsonify(status="ok", backend=socket.gethostname())
    except pymysql.MySQLError:
        return jsonify(status="database unavailable"), 503

@app.get("/db")
def database_demo():
    try:
        with connect() as db:
            with db.cursor() as cursor:
                cursor.execute("SELECT DATABASE(), VERSION()")
                name, version = cursor.fetchone()
        return jsonify(database=name, mysql_version=version, backend=socket.gethostname())
    except pymysql.MySQLError:
        return jsonify(status="database unavailable"), 503

@app.after_request
def backend_header(response):
    response.headers["X-Backend"] = socket.gethostname()
    return response
