#!/usr/bin/env python3
"""Build an Atlassian Document Format (ADF) doc from plain sections on stdin.

Stdin: {"sections": [{"heading": "Impact", "text": "..."},
                      {"heading": "Steps", "list": ["a", "b"]}, ...]}
Stdout: {"type": "doc", "version": 1, "content": [...]}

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


def build(sections):
    content = []
    for sec in sections:
        label = sec.get("heading")
        text = sec.get("text")
        items = sec.get("list")
        if not label or not (text or items):
            continue
        content.append(heading(label))
        content.append(ordered_list(items) if items else para(text))
    if not content:
        content = [para("(no content provided)")]
    return {"type": "doc", "version": 1, "content": content}


if __name__ == "__main__":
    payload = json.load(sys.stdin)
    print(json.dumps(build(payload.get("sections", []))))
