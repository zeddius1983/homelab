#!/usr/bin/env python3
"""Wrapper around upstream plasm_openai.py that logs per-request inference metrics to stderr."""

import argparse
import sys
import time

sys.path.insert(0, "/opt/plasm/arch/gfx1151/tools/serve")
import plasm_openai  # noqa: E402


def _ts():
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


def _format_metrics(finish, timings):
    p_n = timings.get("prompt_n", 0)
    p_ms = timings.get("prompt_ms", 0.0)
    d_n = timings.get("predicted_n", 0)
    d_ms = timings.get("predicted_ms", 0.0)
    steps = timings.get("mtp_steps", 0)
    draft_n = timings.get("draft_n", 0)
    draft_acc = timings.get("draft_n_accepted", 0)

    p_tps = (p_n / (p_ms / 1000.0)) if p_ms > 0 else 0.0
    d_tps = (d_n / (d_ms / 1000.0)) if d_ms > 0 else 0.0

    parts = [
        f"prompt={p_n} tok ({p_ms:.1f} ms, {p_tps:.1f} tok/s)",
        f"decode={d_n} tok ({d_ms:.1f} ms, {d_tps:.1f} tok/s)",
    ]
    if steps > 0:
        avg_step = (steps + draft_acc) / steps
        acc_pct = (100.0 * draft_acc / draft_n) if draft_n > 0 else 0.0
        parts.append(f"mtp={steps} steps ({avg_step:.2f} tok/step, {acc_pct:.0f}% accept)")
    parts.append(f"finish={finish}")
    return " | ".join(parts)


def main():
    ap = argparse.ArgumentParser(description="Plasm OpenAI-compatible server with metrics logging")
    ap.add_argument("--engine", required=True)
    ap.add_argument("--gguf", required=True, help="shard 1 of the UD-Q4_K_M GGUF (tokenizer metadata)")
    ap.add_argument("--udata", required=True, help="llama.cpp src/unicode-data.cpp (Unicode classes)")
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=18563)
    ap.add_argument("--model-id", default="qwen4-35b-a3b-plasm")
    ap.add_argument("-v", "--verbose", action="store_true", help="also log request start details")
    ap.add_argument("-q", "--quiet", action="store_true", help="disable per-request metrics logging")
    a = ap.parse_args()

    orig_run = plasm_openai.App.run

    def logged_run(self, ids, mt, stop):
        if a.verbose and not a.quiet:
            print(
                f"{_ts()} request start prompt={len(ids)} tok max_tokens={mt}",
                file=sys.stderr,
                flush=True,
            )
        result = yield from orig_run(self, ids, mt, stop)
        if result is not None and not a.quiet:
            finish, _ntok, timings = result
            print(f"{_ts()} metrics {_format_metrics(finish, timings)}", file=sys.stderr, flush=True)
        return result

    plasm_openai.App.run = logged_run

    plasm_openai.Handler.app = plasm_openai.App(a)
    srv = plasm_openai.ThreadingHTTPServer((a.host, a.port), plasm_openai.Handler)
    srv.daemon_threads = True
    print("listening on %s:%d" % (a.host, a.port), file=sys.stderr, flush=True)
    srv.serve_forever()


if __name__ == "__main__":
    main()
