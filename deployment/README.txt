# Churn Prediction API — Local Deployment Guide
# ================================================

## Folder structure (everything must be in the same folder)

your_project_folder/
│
├── main.py                  ← FastAPI server
├── requirements.txt         ← Python packages needed
├── churn_model.pkl          ← copy from Phase 2 output
├── label_encoders.pkl       ← copy from Phase 2 output
│
└── templates/
    └── index.html           ← Web UI


## Step 1 — Copy your model files here
Copy these two files from wherever you ran Phase 2 notebook:
  - churn_model.pkl
  - label_encoders.pkl

Both must sit in the SAME folder as main.py.


## Step 2 — Install dependencies
Open terminal in this folder and run:

    pip install -r requirements.txt


## Step 3 — Start the server

    uvicorn main:app --reload

You will see:
    INFO:     Uvicorn running on http://127.0.0.1:8000


## Step 4 — Open the web UI
Go to your browser and open:

    http://localhost:8000

You will see the prediction form. Fill in the product features and click Predict.


## Step 5 — Auto-generated API docs (bonus)
FastAPI generates interactive API documentation automatically:

    http://localhost:8000/docs     ← Swagger UI (try the API here too)
    http://localhost:8000/redoc    ← ReDoc format


## API endpoint summary

GET  /          → serves the web UI
GET  /health    → check server + model status
POST /predict   → send product features, get churn prediction back


## Example POST request (for testing from terminal)

curl -X POST http://localhost:8000/predict \
  -H "Content-Type: application/json" \
  -d '{
    "product_id": "240",
    "total_calls": 500,
    "incoming_calls": 150,
    "outgoing_calls": 350,
    "incoming_pct": 0.30,
    "week1_calls": 130,
    "week2_calls": 120,
    "week3_calls": 110,
    "week4_calls": 5,
    "first_half_calls": 280,
    "second_half_calls": 90,
    "half_period_change_pct": -68.0,
    "days_since_last_call": 12,
    "active_day_span": 28,
    "unlogged_calls": 10,
    "unlogged_pct": 0.02,
    "unique_agents": 8,
    "unique_form_cats": 4,
    "unique_call_days": 25,
    "tech_issue_calls": 20,
    "tech_issue_pct": 0.04,
    "open_tickets": 2,
    "top_department": "Support",
    "top_form_cat": "Other"
  }'


## Expected response

{
  "product_id": "240",
  "churned": 1,
  "churn_probability": 0.8732,
  "risk_level": "Critical",
  "interpretation": "Product 240 is very likely churned. Immediate intervention needed.",
  "key_signals": {
    "week4_calls": 5,
    "days_since_last_call": 12,
    "half_period_change_pct": -68.0,
    "incoming_pct": 0.3
  }
}


