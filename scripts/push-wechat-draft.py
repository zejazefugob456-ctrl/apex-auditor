#!/usr/bin/env python3
"""
WeChat Official Account Draft Pusher (Official API, Zero External Dependencies)
Reads WECHAT_APPID and WECHAT_APPSECRET from environment variables.
"""
import argparse
import json
import mimetypes
import os
import re
import sys
import urllib.request
import uuid


def post_json(url: str, payload: dict) -> dict:
    data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
    req = urllib.request.Request(
        url, data=data, headers={"Content-Type": "application/json; charset=utf-8"}, method="POST"
    )
    with urllib.request.urlopen(req, timeout=20) as resp:
        return json.loads(resp.read().decode("utf-8"))


def post_multipart(url: str, field_name: str, file_path: str) -> dict:
    boundary = f"----ApexBoundary{uuid.uuid4().hex}"
    filename = os.path.basename(file_path)
    mime = mimetypes.guess_type(filename)[0] or "application/octet-stream"
    with open(file_path, "rb") as f:
        file_bytes = f.read()

    body = (
        f"--{boundary}\r\n"
        f'Content-Disposition: form-data; name="{field_name}"; filename="{filename}"\r\n'
        f"Content-Type: {mime}\r\n\r\n"
    ).encode("utf-8") + file_bytes + f"\r\n--{boundary}--\r\n".encode("utf-8")

    req = urllib.request.Request(
        url, data=body, headers={"Content-Type": f"multipart/form-data; boundary={boundary}"}, method="POST"
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read().decode("utf-8"))


def get_stable_token(appid: str, secret: str) -> str:
    res = post_json(
        "https://api.weixin.qq.com/cgi-bin/stable_token",
        {"grant_type": "client_credential", "appid": appid, "secret": secret, "force_refresh": False},
    )
    if "access_token" not in res:
        raise RuntimeError(f"Failed to get stable_token: {res}")
    return res["access_token"]


def upload_cover(token: str, cover_path: str) -> str:
    url = f"https://api.weixin.qq.com/cgi-bin/material/add_material?access_token={token}&type=image"
    res = post_multipart(url, "media", cover_path)
    if "media_id" not in res:
        raise RuntimeError(f"Failed to upload cover: {res}")
    return res["media_id"]


def upload_inline_image(token: str, img_path: str) -> str:
    url = f"https://api.weixin.qq.com/cgi-bin/media/uploadimg?access_token={token}"
    res = post_multipart(url, "media", img_path)
    if "url" not in res:
        raise RuntimeError(f"Failed to upload inline image {img_path}: {res}")
    return res["url"]


def markdown_to_wechat_html(md_text: str, token: str, dry_run: bool = False) -> str:
    lines = md_text.splitlines()
    html_parts = []
    img_re = re.compile(r"!\[(.*?)\]\((.*?)\)")
    for raw in lines:
        line = raw.strip()
        if not line:
            continue
        m = img_re.match(line)
        if m:
            alt, path = m.group(1), m.group(2).strip()
            if os.path.exists(path):
                img_url = "https://mmbiz.qpic.cn/dryrun_mock.png" if dry_run else upload_inline_image(token, path)
                html_parts.append(
                    f'<p style="text-align:center;margin:16px 0;"><img src="{img_url}" alt="{alt}" style="max-width:100%;border-radius:8px;"/></p>'
                )
            continue
        if line.startswith("### "):
            html_parts.append(f'<h3 style="font-size:17px;font-weight:bold;margin:18px 0 8px;">{line[4:]}</h3>')
        elif line.startswith("## "):
            html_parts.append(f'<h2 style="font-size:19px;font-weight:bold;margin:22px 0 10px;border-left:4px solid #6366f1;padding-left:10px;">{line[3:]}</h2>')
        elif line.startswith("# "):
            continue
        elif line.startswith("> "):
            html_parts.append(
                f'<blockquote style="border-left:3px solid #94a3b8;padding:8px 12px;color:#475569;background:#f8fafc;margin:12px 0;">{line[2:]}</blockquote>'
            )
        else:
            formatted = re.sub(r"\*\*(.*?)\*\*", r"<strong>\1</strong>", line)
            formatted = re.sub(r"`(.*?)`", r'<code style="background:#f1f5f9;padding:2px 5px;border-radius:4px;">\1</code>', formatted)
            html_parts.append(f'<p style="font-size:15px;line-height:1.8;margin:10px 0;color:#1e293b;">{formatted}</p>')
    return "\n".join(html_parts)


def main():
    parser = argparse.ArgumentParser(description="Push Markdown article + images to WeChat Official Account Draft Box.")
    parser.add_argument("--title", required=True, help="Article title")
    parser.add_argument("--author", default="AI红队", help="Article author")
    parser.add_argument("--markdown", required=True, help="Path to Markdown file")
    parser.add_argument("--cover", required=True, help="Path to cover image")
    parser.add_argument("--digest", default="", help="Optional summary/digest")
    parser.add_argument("--dry-run", action="store_true", help="Validate Markdown & HTML conversion without calling WeChat API")
    args = parser.parse_args()

    if not os.path.exists(args.markdown):
        raise FileNotFoundError(f"Markdown not found: {args.markdown}")
    if not os.path.exists(args.cover):
        raise FileNotFoundError(f"Cover not found: {args.cover}")

    with open(args.markdown, "r", encoding="utf-8") as f:
        md_text = f.read()

    if args.dry_run:
        html = markdown_to_wechat_html(md_text, token="DRY_RUN", dry_run=True)
        print(json.dumps({"status": "DRY_RUN_OK", "title": args.title, "htmlLength": len(html), "imgCount": html.count("<img ")}, ensure_ascii=False))
        return

    appid = os.environ.get("WECHAT_APPID", "").strip()
    secret = os.environ.get("WECHAT_APPSECRET", "").strip()
    if not appid or not secret:
        print(json.dumps({"status": "MISSING_CREDENTIALS", "error": "Please set WECHAT_APPID and WECHAT_APPSECRET environment variables."}, ensure_ascii=False))
        sys.exit(2)

    token = get_stable_token(appid, secret)
    thumb_media_id = upload_cover(token, args.cover)
    html_content = markdown_to_wechat_html(md_text, token=token, dry_run=False)

    res = post_json(
        f"https://api.weixin.qq.com/cgi-bin/draft/add?access_token={token}",
        {
            "articles": [
                {
                    "title": args.title,
                    "author": args.author,
                    "digest": args.digest[:120] if args.digest else args.title,
                    "content": html_content,
                    "thumb_media_id": thumb_media_id,
                    "need_open_comment": 1,
                    "only_fans_can_comment": 0,
                }
            ]
        },
    )
    if "media_id" not in res:
        raise RuntimeError(f"draft/add failed: {res}")
    print(json.dumps({"status": "DRAFT_CREATED", "media_id": res["media_id"], "title": args.title}, ensure_ascii=False))


if __name__ == "__main__":
    main()
