import os
from pathlib import Path
import sys

os.environ["GHarvest_DB"] = str(
    Path(__file__).parent / "test_commercial_operations.db"
)
os.environ["OPENAI_API_KEY"] = ""
os.environ["LOCAL_LLM_URL"] = ""
os.environ["DEMO_MODE"] = "false"
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import main
from fastapi.testclient import TestClient


def test_commercial_operation_uses_multiple_active_listings(tmp_path):
    original_database = main.DATABASE_PATH
    main.DATABASE_PATH = str(tmp_path / "commercial_operations.db")
    main.init_db()
    try:
        now = main.utc_now()
        with main.db() as conn:
            conn.executemany(
                "INSERT INTO listings("
                "id,farmer_name,crop,quantity,unit,asking_price,market,"
                "latitude,longitude,seller_client_id,status,description,"
                "created_at,updated_at"
                ") VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
                [
                    (
                        "lst-commercial-1",
                        "Farmer One",
                        "Maize",
                        100,
                        "bags",
                        400,
                        "Ejura",
                        7.381,
                        -1.364,
                        "seller-1",
                        "active",
                        "",
                        now,
                        now,
                    ),
                    (
                        "lst-commercial-2",
                        "Farmer Two",
                        "Maize",
                        100,
                        "bags",
                        400,
                        "Techiman",
                        7.589,
                        -1.941,
                        "seller-2",
                        "active",
                        "",
                        now,
                        now,
                    ),
                ],
            )
            conn.commit()

        headers = {"X-Client-ID": "commercial-company-test"}
        with TestClient(main.app) as client:
            created = client.post(
                "/api/v1/commercial/operations",
                headers=headers,
                json={
                    "name": "Kumasi processing procurement",
                    "crop": "Maize",
                    "requested_quantity": 180,
                    "unit": "bags",
                    "destination": "Kumasi",
                    "allocations": [
                        {
                            "listing_id": "lst-commercial-1",
                            "quantity": 80,
                        },
                        {
                            "listing_id": "lst-commercial-2",
                            "quantity": 90,
                        },
                    ],
                },
            )
            assert created.status_code == 200
            operation_id = created.json()["operation_id"]

            listed = client.get(
                "/api/v1/commercial/operations",
                headers=headers,
            )
            assert listed.status_code == 200
            operation = listed.json()["operations"][0]
            assert operation["id"] == operation_id
            assert operation["summary"]["requested"] == 180
            assert operation["summary"]["confirmed"] == 170
            assert operation["summary"]["outstanding"] == 180
            assert len(operation["allocations"]) == 2
    finally:
        main.DATABASE_PATH = original_database
