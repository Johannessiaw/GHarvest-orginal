import os
from pathlib import Path
import sys

os.environ["GHarvest_DB"] = str(
    Path(__file__).parent / "test_transport_requests.db"
)
os.environ["OPENAI_API_KEY"] = ""
os.environ["LOCAL_LLM_URL"] = ""
os.environ["DEMO_MODE"] = "false"
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import main
from fastapi.testclient import TestClient


def test_listing_request_matches_capacity_and_can_be_booked(tmp_path):
    original_database = main.DATABASE_PATH
    main.DATABASE_PATH = str(tmp_path / "transport_requests.db")
    main.init_db()
    try:
        now = main.utc_now()
        with main.db() as conn:
            conn.execute(
                "INSERT INTO listings("
                "id,farmer_name,crop,quantity,unit,asking_price,market,"
                "latitude,longitude,seller_client_id,status,description,"
                "created_at,updated_at"
                ") VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
                (
                    "lst-request-test",
                    "Test Farmer",
                    "Maize",
                    120,
                    "bags",
                    400,
                    "Ejura",
                    7.381,
                    -1.364,
                    "seller-test",
                    "active",
                    "",
                    now,
                    now,
                ),
            )
            conn.executemany(
                "INSERT INTO transporters("
                "id,name,capacity,unit,rating,base_fee,per_unit_fee,"
                "eta_minutes,latitude,longitude,verified,phone"
                ") VALUES(?,?,?,?,?,?,?,?,?,?,?,?)",
                [
                    (
                        "tr-small",
                        "Small Truck",
                        50,
                        "bags",
                        4.2,
                        100,
                        2,
                        30,
                        7.0,
                        -1.0,
                        1,
                        "",
                    ),
                    (
                        "tr-large",
                        "Large Truck",
                        200,
                        "bags",
                        4.8,
                        150,
                        3,
                        45,
                        7.0,
                        -1.0,
                        1,
                        "",
                    ),
                ],
            )
            conn.commit()

        with TestClient(main.app) as client:
            headers = {"X-Client-ID": "transport-request-test"}
            created = client.post(
                "/api/v1/transport/requests",
                headers=headers,
                json={
                    "source_type": "listing",
                    "source_id": "lst-request-test",
                    "origin": "ignored",
                    "destination": "Kumasi",
                    "produce": "ignored",
                    "quantity": 100,
                    "unit": "bags",
                },
            )
            assert created.status_code == 200
            body = created.json()
            assert body["origin"] == "Ejura"
            assert body["produce"] == "Maize"
            assert body["quantity"] == 100
            assert [item["id"] for item in body["providers"]] == ["tr-large"]

            booked = client.post(
                f"/api/v1/transport/requests/{body['request_id']}/book",
                headers=headers,
                json={"transporter_id": "tr-large"},
            )
            assert booked.status_code == 200
            assert booked.json()["status"] == "requested"
            assert booked.json()["transporter"]["id"] == "tr-large"
    finally:
        main.DATABASE_PATH = original_database
