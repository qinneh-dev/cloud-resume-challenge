#!/usr/bin/env bash
# Checks the live site after a deploy. Usage: scripts/smoke_test.sh DOMAIN
# The counter check adds one visit.
set -euo pipefail

site="https://$1"
get=(curl --silent --show-error --max-time 20 --retry 8 --retry-delay 10 --retry-all-errors)

expect() { # name, expected, actual
  if [[ "$3" != *"$2"* ]]; then
    echo "FAIL  $1: expected '$2', got '$3'"
    exit 1
  fi
  echo "ok    $1"
}

expect "home page"        "<h1>Omar Al-Qinneh</h1>" "$("${get[@]}" --fail "$site/")"
expect "PDF resume"       "200 application/pdf"     "$("${get[@]}" -o /dev/null -w '%{http_code} %{content_type}' "$site/omar-al-qinneh-resume.pdf")"
expect "font"             "200 font/woff2"          "$("${get[@]}" -o /dev/null -w '%{http_code} %{content_type}' "$site/assets/inter.woff2")"
expect "missing page"     "404"                     "$("${get[@]}" -o /dev/null -w '%{http_code}' "$site/no-such-page")"
expect "HTTP to HTTPS"    "301 $site/"              "$("${get[@]}" -o /dev/null -w '%{http_code} %{redirect_url}' "http://$1/")"
expect "www to bare"      "301 $site/"              "$("${get[@]}" -o /dev/null -w '%{http_code} %{redirect_url}' "https://www.$1/")"
expect "security headers" "content-security-policy" "$("${get[@]}" --head "$site/" | tr '[:upper:]' '[:lower:]')"
expect "visitor counter"  '{"views": '              "$("${get[@]}" --fail -X POST "$site/api/visitors")"
