import pytest
from langchain_core.messages import AIMessage, HumanMessage
from langchain_core.prompts import ChatPromptTemplate, MessagesPlaceholder
from langchain_core.runnables import RunnableLambda

from tradingagents.agents.analysts.turn import take_turn


class Replies(RunnableLambda):
    def bind_tools(self, tools):
        return self


@pytest.mark.parametrize("final", ["Completed report", ""])
def test_empty_analyst_report_retries_without_tools(final):
    replies = iter([AIMessage(content=""), AIMessage(content=final)])
    calls = []
    def reply(prompt):
        calls.append(prompt)
        return next(replies)
    model = Replies(reply)
    prompt = ChatPromptTemplate.from_messages([
        ("system", "Tools: {tool_names}"), MessagesPlaceholder("messages"),
    ]).partial(tool_names="stock tools")
    if final:
        _, report = take_turn(prompt, model, [], [HumanMessage("NVDA")])
        assert report == final
    else:
        with pytest.raises(ValueError, match="empty final report"):
            take_turn(prompt, model, [], [HumanMessage("NVDA")])
    assert len(calls) == 2
    assert "tools are spent" in calls[1].messages[0].content or "rounds are spent" in calls[1].messages[0].content
