import pytest
from langchain_anthropic import ChatAnthropic
from tradingagents.llm_clients.anthropic_client import NormalizedChatAnthropic


@pytest.mark.parametrize("model,method,expected", [
    ("claude-fable-5-2", None, "json_schema"),
    ("claude-sonnet-5", None, "function_calling"),
    ("claude-fable-5-2", "function_calling", "function_calling"),
])
def test_structured_output_method(monkeypatch, model, method, expected):
    seen = {}
    def bind(self, schema, **kwargs):
        seen.update(kwargs)
        return "bound"
    monkeypatch.setattr(ChatAnthropic, "with_structured_output", bind)
    llm = NormalizedChatAnthropic(model=model, api_key="test")
    assert llm.with_structured_output({}, method=method) == "bound"
    assert seen["method"] == expected
