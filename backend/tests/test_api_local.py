import os
from pathlib import Path
import sys

os.environ['GHarvest_DB'] = str(Path(__file__).parent / 'test_GHarvest.db')
os.environ['OPENAI_API_KEY'] = ''
os.environ['LOCAL_LLM_URL'] = ''
os.environ['DEMO_MODE'] = 'true'
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import main
from fastapi.testclient import TestClient


def test_health():
    with TestClient(main.app) as client:
        r = client.get('/health')
        assert r.status_code == 200
        assert r.json()['status'] == 'ok'
        assert 'marketplace' in r.json()['capabilities']


def test_fresh_database_initializes_cleanly(tmp_path):
    original = main.DATABASE_PATH
    try:
        main.DATABASE_PATH = str(tmp_path / 'fresh.db')
        main.init_db()
        with main.db() as conn:
            assert conn.execute('SELECT COUNT(*) FROM listings').fetchone()[0] >= 1
            assert conn.execute('SELECT COUNT(*) FROM buyers').fetchone()[0] >= 1
            assert conn.execute('SELECT COUNT(*) FROM transporters').fetchone()[0] >= 1
    finally:
        main.DATABASE_PATH = original


def test_driver_tracking_requires_approval_and_only_returns_fresh_nearby_locations():
    original_admin_token = main.TRANSPORT_ADMIN_TOKEN
    main.TRANSPORT_ADMIN_TOKEN = 'test-transport-admin-token'
    try:
        with TestClient(main.app) as client:
            passenger_headers = {'X-Client-ID': 'tracking-map-client'}
            registered = client.post(
                '/api/v1/transport/drivers/register',
                headers={'X-Client-ID': 'driver-registration-client'},
                json={
                    'name': 'Test Driver',
                    'phone': '+233241234567',
                    'vehicle_type': 'taxi',
                    'vehicle_name': 'Test Sedan',
                    'plate_number': 'GT 1234-26',
                },
            )
            assert registered.status_code == 200
            driver_id = registered.json()['driver_id']
            driver_headers = {
                'Authorization': f"Bearer {registered.json()['access_token']}"
            }
            location = {
                'latitude': 6.6885,
                'longitude': -1.6244,
                'heading': 90,
                'is_online': True,
            }
            pending_update = client.put(
                '/api/v1/transport/drivers/me/location',
                headers=driver_headers,
                json=location,
            )
            assert pending_update.status_code == 403

            approved = client.post(
                f'/api/v1/transport/admin/drivers/{driver_id}/approve',
                headers={'X-Transport-Admin-Token': main.TRANSPORT_ADMIN_TOKEN},
            )
            assert approved.status_code == 200
            denied_approval = client.post(
                f'/api/v1/transport/admin/drivers/{driver_id}/approve',
                headers={'X-Transport-Admin-Token': 'wrong-token'},
            )
            assert denied_approval.status_code == 401
            updated = client.put(
                '/api/v1/transport/drivers/me/location',
                headers=driver_headers,
                json=location,
            )
            assert updated.status_code == 200

            nearby = client.get(
                '/api/v1/transport/drivers/nearby',
                params={
                    'latitude': 6.6885,
                    'longitude': -1.6244,
                    'radius_km': 2,
                    'vehicle_type': 'taxi',
                },
                headers=passenger_headers,
            )
            assert [driver['driver_id'] for driver in nearby.json()['drivers']] == [
                driver_id
            ]
            assert 'phone' not in nearby.json()['drivers'][0]
            assert client.get(
                '/api/v1/transport/drivers/nearby',
                params={
                    'latitude': 5.6037,
                    'longitude': -0.1870,
                    'radius_km': 2,
                    'vehicle_type': 'taxi',
                },
                headers=passenger_headers,
            ).json()['drivers'] == []

            with main.db() as conn:
                conn.execute(
                    "UPDATE transport_drivers SET updated_at='2000-01-01T00:00:00+00:00' WHERE id=?",
                    (driver_id,),
                )
            assert client.get(
                '/api/v1/transport/drivers/nearby',
                params={
                    'latitude': 6.6885,
                    'longitude': -1.6244,
                    'vehicle_type': 'taxi',
                },
                headers=passenger_headers,
            ).json()['drivers'] == []

            offline = client.put(
                '/api/v1/transport/drivers/me/location',
                headers=driver_headers,
                json={**location, 'is_online': False},
            )
            assert offline.status_code == 200
            assert client.get(
                '/api/v1/transport/drivers/nearby',
                params={
                    'latitude': 6.6885,
                    'longitude': -1.6244,
                    'vehicle_type': 'taxi',
                },
                headers=passenger_headers,
            ).json()['drivers'] == []
    finally:
        main.TRANSPORT_ADMIN_TOKEN = original_admin_token


def test_market_search():
    with TestClient(main.app) as client:
        r = client.get('/api/v1/market/search?crop=tomato')
        assert r.status_code == 200
        assert r.json()['results']
        assert all('Tomato' in item['crop'] for item in r.json()['results'])


def test_chat_uses_market_tool_and_persists():
    with TestClient(main.app) as client:
        headers = {'X-Client-ID': 'test-client-a'}
        r = client.post('/api/v1/ai/chat', headers=headers, json={'message': 'What is the price of tomatoes?', 'language': 'en-GH'})
        assert r.status_code == 200
        body = r.json()
        assert body['detected_intent'] == 'check_price'
        assert body['tool_result']['results']
        conversation_id = body['conversation_id']
        history = client.get(f'/api/v1/conversations/{conversation_id}', headers=headers)
        assert history.status_code == 200
        assert len(history.json()['messages']) == 2


def test_conversation_isolation():
    with TestClient(main.app) as client:
        r = client.post('/api/v1/ai/chat', headers={'X-Client-ID': 'client-a'}, json={'message': 'hello', 'language': 'en-GH'})
        conversation_id = r.json()['conversation_id']
        denied = client.get(f'/api/v1/conversations/{conversation_id}', headers={'X-Client-ID': 'client-b'})
        assert denied.status_code == 404


def test_listing_order_and_demo_payment_flow():
    with TestClient(main.app) as client:
        farmer_headers = {'X-Client-ID': 'farmer-a'}
        buyer_headers = {'X-Client-ID': 'buyer-aa'}
        farmer = client.post('/api/v1/produce/listings', headers=farmer_headers, json={
            'farmer_name': 'Test Farm', 'crop': 'Okra', 'quantity': 10, 'unit': 'bags',
            'asking_price': 250, 'market': 'Kumasi'
        })
        assert farmer.status_code == 200
        listing_id = farmer.json()['listing_id']
        order = client.post('/api/v1/orders', headers=buyer_headers, json={
            'buyer_name': 'Buyer A', 'listing_id': listing_id, 'quantity': 2,
            'delivery_location': 'Kumasi'
        })
        assert order.status_code == 200
        order_id = order.json()['order_id']
        visible = client.get('/api/v1/orders', headers=buyer_headers)
        assert any(item['id'] == order_id for item in visible.json()['orders'])
        assert next(item for item in visible.json()['orders'] if item['id'] == order_id)['can_pay'] is True
        hidden = client.get('/api/v1/orders', headers={'X-Client-ID': 'buyer-bb'})
        assert all(item['id'] != order_id for item in hidden.json()['orders'])
        paid = client.post(f'/api/v1/orders/{order_id}/pay', headers=buyer_headers)
        assert paid.status_code == 200
        assert paid.json()['payment_status'] == 'paid'


def test_listing_category_and_description_are_shared():
    with TestClient(main.app) as client:
        headers = {'X-Client-ID': 'shared-listing-farmer'}
        created = client.post('/api/v1/produce/listings', headers=headers, json={
            'farmer_name': 'Shared Farm', 'crop': 'White maize', 'category': 'cereals',
            'description': 'Dry maize harvested this season.', 'quantity': 12, 'unit': 'bags',
            'asking_price': 300, 'market': 'Techiman',
            'latitude': 7.5864, 'longitude': -1.9382
        })
        assert created.status_code == 200
        listings = client.get('/api/v1/produce/listings', headers=headers)
        assert listings.status_code == 200, listings.text
        assert 'results' in listings.json(), listings.text
        listing = next(item for item in listings.json()['results'] if item['id'] == created.json()['listing_id'])
        assert listing['category'] == 'cereals'
        assert listing['description'] == 'Dry maize harvested this season.'
        assert listing['latitude'] == 7.5864
        assert listing['longitude'] == -1.9382


def test_profile_and_composite_kofi_tools():
    with TestClient(main.app) as client:
        headers = {'X-Client-ID': 'profile-test'}
        saved = client.put('/api/v1/profile', headers=headers, json={
            'name': 'Ama Farm', 'role': 'farmer', 'phone': '0550000000', 'email': 'ama@example.com', 'location': 'Kumasi'
        })
        assert saved.status_code == 200
        assert saved.json()['name'] == 'Ama Farm'
        read = client.get('/api/v1/profile', headers=headers)
        assert read.status_code == 200
        assert read.json()['location'] == 'Kumasi'

        chat = client.post('/api/v1/ai/chat', headers=headers, json={
            'message': 'I have 20 bags of maize. What is the price, find a buyer and a truck for me.',
            'language': 'en-GH', 'latitude': 6.6885, 'longitude': -1.6244,
        })
        assert chat.status_code == 200
        assert chat.json()['detected_intent'] == 'check_price'
        assert set(chat.json()['tool_used'].split(',')) >= {'check_price', 'find_buyer', 'find_transport'}
