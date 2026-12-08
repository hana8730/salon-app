#!/usr/bin/env bash
set -uo pipefail

FIREBASE_URL="https://salon-app-c1357-default-rtdb.asia-southeast1.firebasedatabase.app/reservations.json"
TOMORROW="${TARGET_DATE:-$(TZ='Asia/Tokyo' date -d tomorrow +%Y-%m-%d)}"

echo "対象日: ${TOMORROW}"

curl -sf "$FIREBASE_URL" -o reservations.json

jq -c --arg date "$TOMORROW" '
  (to_entries | map(.value)) as $all
  | $all
  | map(select(.date == $date and .status != "cancelled" and ((.lineUserId // "") != "")))
' reservations.json > targets.json

COUNT=$(jq 'length' targets.json)
echo "送信対象: ${COUNT}件"

if [ "$COUNT" -eq 0 ]; then
  echo "送信対象なし。終了します。"
  exit 0
fi

jq -c '.[]' targets.json | while IFS= read -r row; do
  NAME=$(echo "$row"   | jq -r '.customerName')
  TIME=$(echo "$row"   | jq -r '.time')
  USERID=$(echo "$row" | jq -r '.lineUserId')
  TEXT="${NAME}様
美容室アイシスです
明日${TIME} ご来店予定です。
よろしくお願いします"

  PAYLOAD=$(jq -n --arg to "$USERID" --arg text "$TEXT" '{to:$to, messages:[{type:"text", text:$text}]}')

  RESP=$(curl -s -w "\n%{http_code}" -X POST https://api.line.me/v2/bot/message/push \
    -H "Content-Type: application/json" \
    -H "Authorization: Bearer ${LINE_CHANNEL_ACCESS_TOKEN}" \
    -d "$PAYLOAD")

  STATUS=$(echo "$RESP" | tail -n1)
  BODY=$(echo "$RESP" | sed '$d')

  if [ "$STATUS" = "200" ]; then
    echo "✓ ${NAME}様（${TIME}）に送信完了"
  else
    echo "✗ ${NAME}様（${TIME}）への送信失敗（status=${STATUS}）: ${BODY}"
  fi
done
