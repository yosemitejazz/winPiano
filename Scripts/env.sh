# Source before swift commands in Git Bash when SDKROOT is missing from the current process.
export SDKROOT="${SDKROOT:-$(powershell -NoProfile -Command "[Environment]::GetEnvironmentVariable('SDKROOT','User')" | tr -d '\r')}"
