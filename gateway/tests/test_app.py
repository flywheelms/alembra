import pytest
from fastapi.testclient import TestClient

from alembra_gateway import API, __version__
from alembra_gateway.__main__ import parse_args
from alembra_gateway.app import create_app
from alembra_gateway.device import device_id
from alembra_gateway.settings import Settings, is_loopback

LOCAL = "http://127.0.0.1:4001"


@pytest.fixture
def device(tmp_path):
    return TestClient(create_app(Settings(device=True, port=4001), home=tmp_path), base_url=LOCAL)


def test_health_reports_the_mode(device):
    r = device.get("/healthz")
    assert r.status_code == 200
    assert r.json() == {"status": "ok", "mode": "device", "version": __version__}


def test_status_matches_the_client_contract(device):
    body = device.get("/api/v1/device").json()
    assert set(body) == {"version", "api", "deviceId", "deviceName"}
    assert body["api"] == API
    assert body["version"] == __version__
    assert body["deviceName"]


def test_the_device_id_is_stable(device, tmp_path):
    first = device.get("/api/v1/device").json()["deviceId"]
    assert device.get("/api/v1/device").json()["deviceId"] == first
    assert device_id(tmp_path) == first


def test_cloud_mode_has_no_device_routes(tmp_path):
    cloud = TestClient(create_app(Settings(), home=tmp_path), base_url="http://127.0.0.1:4000")
    assert cloud.get("/healthz").json()["mode"] == "cloud"
    assert cloud.get("/api/v1/device").status_code == 404


@pytest.mark.parametrize(
    "origin",
    ["https://alembra.org", "https://www.alembra.org", "http://localhost:5173", "http://127.0.0.1:8080"],
)
def test_cors_allows_alembra_and_local_builds(device, origin):
    r = device.options("/api/v1/device", headers={"Origin": origin, "Access-Control-Request-Method": "GET"})
    assert r.status_code == 200
    assert r.headers["access-control-allow-origin"] == origin
    r = device.get("/api/v1/device", headers={"Origin": origin})
    assert r.headers["access-control-allow-origin"] == origin


@pytest.mark.parametrize("origin", ["https://evil.example", "http://alembra.org", "https://alembra.org.evil.example"])
def test_cors_refuses_other_origins(device, origin):
    r = device.options("/api/v1/device", headers={"Origin": origin, "Access-Control-Request-Method": "GET"})
    assert r.status_code == 400
    assert "access-control-allow-origin" not in r.headers
    assert "access-control-allow-origin" not in device.get("/api/v1/device", headers={"Origin": origin}).headers


def test_extra_origins_can_be_allowed(tmp_path):
    app = create_app(Settings(device=True, extra_origins=("https://staging.example",)), home=tmp_path)
    r = TestClient(app, base_url=LOCAL).get("/healthz", headers={"Origin": "https://staging.example"})
    assert r.headers["access-control-allow-origin"] == "https://staging.example"


def test_answers_the_older_private_network_preflight(device):
    r = device.options(
        "/api/v1/device",
        headers={
            "Origin": "https://alembra.org",
            "Access-Control-Request-Method": "GET",
            "Access-Control-Request-Private-Network": "true",
        },
    )
    assert r.status_code == 200
    assert r.headers["access-control-allow-private-network"] == "true"
    plain = device.options(
        "/api/v1/device", headers={"Origin": "https://alembra.org", "Access-Control-Request-Method": "GET"}
    )
    assert "access-control-allow-private-network" not in plain.headers


def test_a_loopback_gateway_refuses_other_host_names(tmp_path):
    # A DNS-rebinding page reaches 127.0.0.1 under its own host name.
    app = create_app(Settings(device=True), home=tmp_path)
    assert TestClient(app, base_url="http://rebind.example:4001").get("/healthz").status_code == 400
    assert TestClient(app, base_url="http://localhost:4001").get("/healthz").status_code == 200


def test_binds_to_loopback_by_default():
    s = parse_args([])
    assert (s.host, s.port, s.device) == ("127.0.0.1", 4000, False)
    d = parse_args(["--device"])
    assert (d.host, d.port, d.device) == ("127.0.0.1", 4001, True)


def test_other_addresses_need_allow_remote_and_never_in_device_mode():
    with pytest.raises(SystemExit):
        parse_args(["--host", "0.0.0.0"])
    assert parse_args(["--host", "0.0.0.0", "--allow-remote"]).host == "0.0.0.0"
    with pytest.raises(SystemExit):
        parse_args(["--device", "--host", "0.0.0.0", "--allow-remote"])


def test_loopback_addresses():
    assert all(is_loopback(h) for h in ["127.0.0.1", "127.0.0.2", "::1", "[::1]", "localhost"])
    assert not any(is_loopback(h) for h in ["0.0.0.0", "192.168.1.5", "example.com"])
