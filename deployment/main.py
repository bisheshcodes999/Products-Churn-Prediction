# =============================================================================
# PROJECT : Customer Call Logs – Churn Prediction - Ambition Guru Data ( Case Study )
# PHASE   : 3 — FastAPI Deployment (Local)
# FILE    : main.py
# RUN     : uvicorn main:app --reload
# DOCS    : http://localhost:8000/docs  (auto-generated Swagger UI)
# =============================================================================

from fastapi import FastAPI, HTTPException
from fastapi.responses import HTMLResponse
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field
import pickle
import numpy as np
import os
from sklearn.preprocessing import LabelEncoder
import joblib

# =============================================================================
# 1. LOAD MODEL & ENCODERS AT STARTUP
# =============================================================================

BASE_DIR = os.path.dirname(os.path.abspath(__file__))

try:
    with open(os.path.join(BASE_DIR, "churn_model.pkl"), "rb") as f:
        model = pickle.load(f)
    with open(os.path.join(BASE_DIR, "label_encoders.pkl"), "rb") as f:
        encoders_dict = joblib.load(f)
    le_dept = encoders_dict["department"]
    le_form = encoders_dict["form_cat"]
    print("Model and encoders loaded successfully.")
except FileNotFoundError as e:
    raise RuntimeError(
        f"Model file not found: {e}\n"
        "Make sure churn_model.pkl and label_encoders.pkl are in the same folder as main.py"
    )


# =============================================================================
# 2. FASTAPI APP SETUP
# =============================================================================

app = FastAPI(
    title="Customer Churn Prediction API",
    description="Predicts churn probability for a product based on call log features.",
    version="1.0.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)


# =============================================================================
# 3. INPUT SCHEMA
# =============================================================================

class ProductFeatures(BaseModel):
    product_id: str = Field(...,  example="240")
    total_calls: int = Field(...,  example=500,
                             description="Total calls in the month")
    incoming_calls: int = Field(...,  example=150,
                                description="Calls initiated by customer")
    outgoing_calls: int = Field(...,  example=350,
                                description="Calls made by agent")
    incoming_pct: float = Field(...,  example=0.30,
                                description="incoming / total (0 to 1)")
    week1_calls: int = Field(...,  example=130,
                             description="Calls in Dec 16-22")
    week2_calls: int = Field(...,  example=120,
                             description="Calls in Dec 23-29")
    week3_calls: int = Field(...,  example=110,
                             description="Calls in Dec 30 - Jan 5")
    week4_calls: int = Field(...,  example=5,
                             description="Calls in Jan 6-14")
    first_half_calls: int = Field(...,  example=280,
                                  description="Calls in Dec 16-31")
    second_half_calls: int = Field(...,  example=90,
                                   description="Calls in Jan 1-14")
    half_period_change_pct: float = Field(...,  example=-
                                          68.0, description="% change second vs first half")
    days_since_last_call: int = Field(...,  example=12,
                                      description="Days since last call from Jan 14")
    active_day_span: int = Field(...,  example=28,
                                 description="Days between first and last call")
    unlogged_calls: int = Field(...,  example=10,
                                description="Number of unlogged calls")
    unlogged_pct: float = Field(...,  example=0.02,
                                description="unlogged / total (0 to 1)")
    unique_agents: int = Field(...,  example=8,
                               description="How many different agents handled it")
    unique_form_cats: int = Field(...,  example=4,
                                  description="How many different issue types")
    unique_call_days: int = Field(...,  example=25,
                                  description="How many distinct days had calls")
    tech_issue_calls: int = Field(...,  example=20,
                                  description="Technical issue / user difficulty calls")
    tech_issue_pct: float = Field(...,  example=0.04,
                                  description="tech issues / total (0 to 1)")
    open_tickets: int = Field(...,  example=2,
                              description="Open / processing / reopened tickets")
    top_department: str = Field(...,  example="Support",
                                description="Most common department")
    top_form_cat: str = Field(...,  example="Other",
                              description="Most common form category")


# =============================================================================
# 4. HELPER — ENCODE CATEGORICALS SAFELY
#    If a new department name arrives that wasn't in training,
#    we default to 0 instead of crashing the API
# =============================================================================

def safe_encode(encoder, value: str) -> int:
    if value in encoder.classes_:
        return int(encoder.transform([value])[0])
    return 0   # unknown category → default


def build_feature_vector(data: ProductFeatures) -> np.ndarray:
    dept_enc = safe_encode(le_dept, data.top_department)
    form_enc = safe_encode(le_form, data.top_form_cat)

    features = [
        data.total_calls,
        data.incoming_calls,
        data.outgoing_calls,
        data.incoming_pct,
        data.week1_calls,
        data.week2_calls,
        data.week3_calls,
        data.week4_calls,
        data.first_half_calls,
        data.second_half_calls,
        data.half_period_change_pct,
        data.days_since_last_call,
        data.active_day_span,
        data.unlogged_calls,
        data.unlogged_pct,
        data.unique_agents,
        data.unique_form_cats,
        data.unique_call_days,
        data.tech_issue_calls,
        data.tech_issue_pct,
        data.open_tickets,
        dept_enc,
        form_enc,
    ]
    return np.array(features).reshape(1, -1)


# =============================================================================
# 5. API ENDPOINTS
# =============================================================================

@app.get("/", response_class=HTMLResponse, include_in_schema=False)
def serve_ui():
    """Serve the prediction web UI at the root URL."""
    ui_path = os.path.join(BASE_DIR, "templates", "index.html")
    with open(ui_path, "r", encoding="utf-8") as f:
        return f.read()


@app.get("/health")
def health_check():
    """Quick check that the server and model are running."""
    return {
        "status": "ok",
        "model_type": type(model).__name__,
        "departments_known": list(le_dept.classes_),
        "form_cats_known": list(le_form.classes_),
    }


@app.post("/predict")
def predict_churn(data: ProductFeatures):
    """
    Predict churn for a single product.

    Returns:
    - churned (0 or 1)
    - churn_probability (0.0 to 1.0)
    - risk_level (Low / Medium / High / Critical)
    - interpretation (plain English explanation)
    """
    try:
        X = build_feature_vector(data)
        churn_pred = int(model.predict(X)[0])
        churn_proba = round(float(model.predict_proba(X)[0][1]), 4)

        # Risk level buckets
        if churn_proba < 0.30:
            risk_level = "Low"
            interpretation = f"Product {data.product_id} is likely retained. No immediate action needed."
        elif churn_proba < 0.55:
            risk_level = "Medium"
            interpretation = f"Product {data.product_id} shows early disengagement signs. Monitor closely."
        elif churn_proba < 0.75:
            risk_level = "High"
            interpretation = f"Product {data.product_id} is at high churn risk. Consider a re-engagement call."
        else:
            risk_level = "Critical"
            interpretation = f"Product {data.product_id} is very likely churned. Immediate intervention needed."

        return {
            "product_id": data.product_id,
            "churned": churn_pred,
            "churn_probability": churn_proba,
            "risk_level": risk_level,
            "interpretation": interpretation,
            "key_signals": {
                "week4_calls": data.week4_calls,
                "days_since_last_call": data.days_since_last_call,
                "half_period_change_pct": data.half_period_change_pct,
                "incoming_pct": data.incoming_pct,
            },
        }

    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))
