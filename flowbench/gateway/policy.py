"""Closed protocol surface for the mock gateway. No upstream/URL proxy exists."""
import json

MODEL = "deepseek-flash"
ALLOWED_TOOLS = {"write_file", "read_file", "check_syntax", "submit"}


class PolicyError(ValueError):
    pass


def validate_request(path, body, model=MODEL, *, response_token_limit=8192):
    if path not in {"/v1/chat/completions", "/v1/messages", "/v1/messages/count_tokens"}:
        raise PolicyError("unsupported endpoint")
    if not isinstance(body, dict) or body.get("model") != model:
        raise PolicyError("unapproved model")
    common = {"model", "messages", "stream", "temperature", "top_p", "max_tokens", "tools", "tool_choice", "stop"}
    allowed = common | ({"system", "metadata", "thinking", "top_k", "stop_sequences"} if "/messages" in path else {"stream_options", "max_completion_tokens", "frequency_penalty", "presence_penalty", "seed"})
    unknown = set(body) - allowed
    if unknown:
        raise PolicyError(f"unsupported fields: {sorted(unknown)}")
    messages = body.get("messages")
    if not isinstance(messages, list) or not messages or any(not isinstance(m, dict) or m.get("role") not in {"user", "assistant", "system", "tool"} for m in messages):
        raise PolicyError("messages must be a nonempty list of valid message objects")
    if "stream" in body and type(body["stream"]) is not bool:
        raise PolicyError("stream must be boolean")
    if "stream_options" in body and (not isinstance(body["stream_options"], dict) or set(body["stream_options"]) - {"include_usage"}):
        raise PolicyError("invalid stream options")
    choice = body.get("tool_choice")
    if choice is not None and choice not in ("auto", "none", "required"):
        if not isinstance(choice, dict) or choice.get("type") not in {"auto", "any", "none", "tool", "function"}:
            raise PolicyError("invalid tool choice")
    for key in ("max_tokens", "max_completion_tokens"):
        if key in body and (type(body[key]) is not int or body[key] <= 0 or (response_token_limit is not None and body[key] > response_token_limit)):
            raise PolicyError("invalid token limit")
    # DeepSeek raw Messages HTTP accepts omitted max_tokens. Strict mock mode
    # still checks the conventional Anthropic requirement for executor tests.
    if path == "/v1/messages" and response_token_limit is not None and "max_tokens" not in body:
        raise PolicyError("Anthropic messages require max_tokens")
    tools = body.get("tools", [])
    if not isinstance(tools, list):
        raise PolicyError("tools must be a list")
    for tool in tools:
        if not isinstance(tool, dict):
            raise PolicyError("invalid tool")
        if "/messages" in path:
            if set(tool) - {"name", "description", "input_schema", "cache_control"}:
                raise PolicyError("hosted/server tools are forbidden")
            name = tool.get("name")
        else:
            if tool.get("type") != "function" or set(tool) - {"type", "function"}:
                raise PolicyError("only client function tools are allowed")
            if not isinstance(tool.get("function"), dict):
                raise PolicyError("invalid function tool")
            name = tool["function"].get("name")
        if name not in ALLOWED_TOOLS:
            raise PolicyError("tool not in fixture allowlist")
    # Do not search prompts for URL strings: quoted task data is not a network tool.
    if len(json.dumps(body)) > 1_000_000:
        raise PolicyError("request too large")

