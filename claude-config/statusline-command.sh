#!/usr/bin/env bash
input=$(cat)

cwd=$(echo "$input" | jq -r '.cwd')
model=$(echo "$input" | jq -r '.model.display_name')
fast=$(echo "$input" | jq -r '.fast_mode')
effort=$(echo "$input" | jq -r '.effort.level')
pct=$(echo "$input" | jq -r '.context_window.used_percentage')
ctx_size=$(echo "$input" | jq -r '.context_window.context_window_size')
rl_5h=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage')
rl_7d=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage')

# Fast mode label
if [ "$fast" = "true" ]; then
  fast_label="⚡fast"
else
  fast_label="fast:off"
fi

# Progress bar (10 blocks)
filled=$(( pct / 10 ))
bar=""
for i in $(seq 1 10); do
  if [ "$i" -le "$filled" ]; then
    bar="${bar}█"
  else
    bar="${bar}░"
  fi
done

# Token count as Xk / Yk
used_k=$(( pct * ctx_size / 100 / 1000 ))
total_k=$(( ctx_size / 1000 ))

# Rate limit bars (5 blocks each)
make_bar() {
  local p=$1 n=$2 b=""
  local filled=$(( p * n / 100 ))
  for i in $(seq 1 $n); do
    if [ "$i" -le "$filled" ]; then b="${b}█"; else b="${b}░"; fi
  done
  echo "$b"
}
bar_5h=$(make_bar "$rl_5h" 5)
bar_7d=$(make_bar "$rl_7d" 5)

printf '\033[0;36m%s\033[0m | \033[0;33m%s\033[0m | \033[0;32m%s\033[0m | \033[0;90m%s\033[0m | \033[0;35m[%s] %dk/%dk\033[0m | \033[0;31m5h:[%s]%d%% 7d:[%s]%d%%\033[0m' \
  "$cwd" "$model" "$fast_label" "$effort" "$bar" "$used_k" "$total_k" \
  "$bar_5h" "$rl_5h" "$bar_7d" "$rl_7d"
