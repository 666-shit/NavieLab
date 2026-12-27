export CLANG_MODULE_CACHE_PATH="$PWD/.build/modules"
export SWIFT_MODULECACHE_PATH="$CLANG_MODULE_CACHE_PATH"
mkdir -p "$CLANG_MODULE_CACHE_PATH" .build/cache .build/config .build/security
spm() {
  local sub="$1"; shift
  swift "$sub" --cache-path "$PWD/.build/cache" --config-path "$PWD/.build/config" --security-path "$PWD/.build/security" --disable-sandbox "$@"
}
