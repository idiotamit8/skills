#!/usr/bin/env python3
"""Build an Atlassian Document Format (ADF) doc from plain sections on stdin.

Stdin: {"sections": [{"heading": "Impact", "text": "..."},
                      {"heading": "Steps", "list": ["a", "b"]},
                      {"heading": "Config", "list": ["a", "b"], "list_type": "bullet"}]}
Stdout: {"type": "doc", "version": 1, "content": [...]}

"list_type" is "ordered" (default) or "bullet". "heading" may be omitted to
emit a bare list/paragraph with no heading above it.

Shared by jira_create_card.sh (issue description) and jira_log_session.sh
(work-session comment) so ADF JSON is built in exactly one place.
"""
import json
import sys


def para(text):
    return {"type": "paragraph", "content": [{"type": "text", "text": text}]}


def heading(text):
    return {"type": "heading", "attrs": {"level": 3}, "content": [{"type": "text", "text": text}]}


def ordered_list(items):
    return {
        "type": "orderedList",
        "attrs": {"order": 1},
        "content": [{"type": "listItem", "content": [para(item)]} for item in items],
    }


def bullet_list(items):
    return {
        "type": "bulletList",
        "content": [{"type": "listItem", "content": [para(item)]} for item in items],
    }


def build(sections):
    content = []
    for sec in sections:
        label = sec.get("heading")
        text = sec.get("text")
        items = sec.get("list")
        if not (label or text or items):
            continue
        if label:
            content.append(heading(label))
        if items:
            content.append(bullet_list(items) if sec.get("list_type") == "bullet" else ordered_list(items))
        elif text:
            content.append(para(text))
    if not content:
        content = [para("(no content provided)")]
    return {"type": "doc", "version": 1, "content": content}


if __name__ == "__main__":
    payload = json.load(sys.stdin)
    print(json.dumps(build(payload.get("sections", []))))
