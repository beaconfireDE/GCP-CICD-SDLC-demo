import functions_framework

from main import MESSAGE


def client():
    # Run the function the same way Google Cloud does, inside a test web app
    app = functions_framework.create_app(target="sales_api", source="main.py")
    return app.test_client()


def test_home_returns_message():
    resp = client().get("/")
    assert resp.status_code == 200
    assert resp.get_json()["message"] == MESSAGE


def test_health():
    assert client().get("/health").get_json() == {"status": "ok"}


def test_message_follows_naming_rule():
    # Team rule: the message must start with "Sales API".
    # Live demo: change MESSAGE to "hello" -> CI turns red.
    # (The merge is only blocked if branch protection requires this check.)
    assert MESSAGE.startswith("Sales API")
