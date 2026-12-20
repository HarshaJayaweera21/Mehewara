from app import llm


def test_placeholder_gemini_key_counts_as_not_configured(monkeypatch):
    # infra/scripts/put-secrets.sh stores PLACEHOLDER when no Gemini key is given
    monkeypatch.setattr(llm.settings, "gemini_api_key", "PLACEHOLDER")
    assert llm.is_llm_configured() is False
