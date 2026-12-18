#!/usr/bin/env bash
# =====================================================================
# منظومة المدارس الليبية (نسخة الكمبيوتر المحلي) — مثبّت لينكس الصغير
# ---------------------------------------------------------------------
# ملف صغير ينزّل أحدث حزمة .deb رسمية ويتحقق من بصمتها SHA256 ثم يثبّتها.
#
# الاستخدام (سطر واحد يُنصح به للمدارس):
#   curl -fsSL https://raw.githubusercontent.com/spos-systems/downloads-school-pc-platform/main/Libyan-School-PC-Linux-Install.sh | sudo bash
# أو:
#   chmod +x Libyan-School-PC-Linux-Install.sh && sudo ./Libyan-School-PC-Linux-Install.sh
# أو (تثبيت نظيف تماماً يمسح بيانات أي تجارب سابقة على هذا الجهاز):
#   sudo ./Libyan-School-PC-Linux-Install.sh --fresh
#
# مصادر مظهر التحديث (بترتيب المحاولة): raw.githubusercontent ثم jsDelivr.
# قراءة JSON على ثلاث طبقات: python3 (الأدق) ثم awk ثم grep — وأي فشل
# في التحليل لا يوقف السكربت: يسقط إلى حل أحدث حزمة من ريليز latest.
#
# دروس موروثة من مثبّت صولة: نسخة Snap من curl محصورة داخل /tmp خاص بها،
# لذا نفضّل wget ونكتب عبر stdout مع curl، ولا ملفات مؤقتة للتحليل.
#
# (v2.3.6) درس موجة الأيقونة المفقودة: لو خرجت حزمة يوماً بلا ملف .desktop
# فالسكربت يكتب واحداً بنفسه بعد التثبيت — الأيقونة في القائمة مضمونة.
# =====================================================================
set -euo pipefail

MANIFEST_URLS=(
  "https://raw.githubusercontent.com/spos-systems/downloads-school-pc-platform/main/latest.json"
  "https://cdn.jsdelivr.net/gh/spos-systems/downloads-school-pc-platform@main/latest.json"
)
PKG_NAME="school-pc-platform"
DESKTOP_FILE="school-pc-platform.desktop"
DESKTOP_ICON="school-pc-platform"
APP_TITLE="منظومة المدارس الليبية"
FRESH_RESET=0

[ "${1:-}" = "--fresh" ] && FRESH_RESET=1

fallback_deb_url() {
  local latest_api="https://api.github.com/repos/spos-systems/downloads-school-pc-platform/releases/latest"
  local json
  json=$(read_url "$latest_api" 2>/dev/null) || return 1
  printf '%s' "$json" | grep -o '"browser_download_url": *"[^"]*LibyanSchoolSystem-Linux-x64-v[0-9.]*\.deb"' \
    | head -1 | sed 's/.*"\(https[^"]*\)"/\1/'
}

say()  { printf '\033[1;32m%s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m%s\033[0m\n' "$*"; }
err()  { printf '\033[1;31m%s\033[0m\n' "$*" >&2; }

[ "$(id -u)" -eq 0 ] || { err "شغّل السكربت بصلاحية الجذر (sudo)"; exit 1; }
command -v curl >/dev/null 2>&1 || command -v wget >/dev/null 2>&1 || { err "مطلوب curl أو wget للتثبيت"; exit 1; }

# ---------- أدوات التنزيل — آمنة ضد إصدار Snap من curl ----------
download() { # <url> <output-file>
  if command -v wget >/dev/null 2>&1; then
    if wget --tries=3 --timeout=30 -O "$2" "$1"; then return 0; fi
    command -v curl >/dev/null 2>&1 || return 1
    warn "تعذر wget — إعادة المحاولة عبر curl…"
  fi
  curl -fSL --retry 3 --retry-delay 2 --connect-timeout 15 "$1" > "$2"
}
read_url() { # <url> — يطبع المحتوى على stdout
  if command -v wget >/dev/null 2>&1; then
    if wget -q --tries=2 --timeout=20 -O - "$1"; then return 0; fi
  fi
  curl -fsSL --retry 2 --retry-delay 2 --connect-timeout 15 "$1"
}

say "=== منظومة المدارس الليبية — مثبّت لينكس (نسخة الكمبيوتر المحلي) ==="

# ---------- 0) تثبيت نظيف (اختياري): مسح بيانات تجارب سابقة ----------
if [ "$FRESH_RESET" = "1" ] && [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != "root" ]; then
  UH=$(getent passwd "$SUDO_USER" | cut -d: -f6)
  for d in "$UH/.config/libyan-school-system" "$UH/.config/منظومة المدارس الليبية" "$UH/.config/Libyan School System"; do
    if [ -d "$d" ]; then
      rm -rf "$d" && warn "مسحنا بيانات التطبيق السابقة: $d (وضع --fresh)"
    fi
  done
fi

# ---------- 1) أحدث إصدار من مظهر التحديث ----------
MANIFEST_JSON=""
for u in "${MANIFEST_URLS[@]}"; do
  if t=$(read_url "$u" 2>/dev/null); then MANIFEST_JSON="$t"; fi
  [ -n "$MANIFEST_JSON" ] && break
done

VERSION=""
DEB_URL=""
DEB_SHA=""
DEB_SIZE_MB=""
if [ -n "$MANIFEST_JSON" ]; then
  if command -v python3 >/dev/null 2>&1; then
    if PYV=$(printf '%s' "$MANIFEST_JSON" | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
except Exception:
    d = {}
deb = d.get("deb") if isinstance(d.get("deb"), dict) else {}
print(d.get("latest_version") or "")
print(deb.get("url") or "")
print(deb.get("sha256") or "")
print(int(deb.get("size_mb") or 0) or "")' 2>/dev/null); then
      VERSION=$(printf '%s\n' "$PYV" | sed -n '1p')
      DEB_URL=$(printf '%s\n' "$PYV" | sed -n '2p')
      DEB_SHA=$(printf '%s\n' "$PYV" | sed -n '3p')
      DEB_SIZE_MB=$(printf '%s\n' "$PYV" | sed -n '4p')
    fi
  fi
  if [ -z "$DEB_URL" ]; then
    DEB_BLOCK=$(printf '%s\n' "$MANIFEST_JSON" | awk '/"deb"[[:space:]]*:[[:space:]]*\{/{f=1} f{print; if (/\}/) exit}' 2>/dev/null || true)
    if [ -n "$DEB_BLOCK" ]; then
      DEB_URL=$(printf '%s\n' "$DEB_BLOCK" | grep -o '"url"[^,}]*' | head -1 | sed 's/.*: *"\([^"]*\)".*/\1/' || true)
      DEB_SHA=$(printf '%s\n' "$DEB_BLOCK" | grep -o '"sha256"[^,}]*' | head -1 | sed 's/.*: *"\([^"]*\)".*/\1/' || true)
    fi
    [ -z "$VERSION" ] && VERSION=$(printf '%s\n' "$MANIFEST_JSON" | grep -o '"latest_version"[^,]*' | head -1 | sed 's/.*: *"\([^"]*\)".*/\1/' || true)
  fi
fi
case "$DEB_URL" in
  https://*.deb) : ;;
  *) DEB_URL="" ;;
esac
if [ -z "$DEB_SHA" ] || ! printf '%s' "$DEB_SHA" | grep -Eq '^[0-9a-fA-F]{64}$'; then DEB_SHA=""; fi
if [ -z "$DEB_URL" ]; then
  DEB_URL="$(fallback_deb_url || true)"
  warn "تعذر قراءة مظهر التحديث — سنحل أحدث حزمة مرقّمة من ريليز latest (بلا تحقق بصمة)"
fi
say "أحدث إصدار: ${VERSION:-غير معروف — حُلّ من ريليز latest}"
say "الحزمة: $DEB_URL"

# ---------- 2) التنزيل ----------
TMPDEB="$(mktemp --suffix=.deb)"
trap 'rm -f "$TMPDEB" 2>/dev/null || true' EXIT
if [ -n "$DEB_SIZE_MB" ]; then
  say "جارٍ تنزيل الحزمة (نحو ${DEB_SIZE_MB} ميغابايت)…"
else
  say "جارٍ تنزيل الحزمة…"
fi
if ! download "$DEB_URL" "$TMPDEB"; then
  err "تعذر تنزيل الحزمة — تحقق من الاتصال بالإنترنت وأعد المحاولة"
  err "أو ثبّت يدوياً:  wget -O /tmp/school.deb $DEB_URL && sudo apt install /tmp/school.deb"
  exit 1
fi
say "تم التنزيل: $(du -h "$TMPDEB" | cut -f1)"

# ---------- 3) فحص الحزمة والتحقق من البصمة ----------
if [ ! -s "$TMPDEB" ]; then
  err "الملف المنزّل فارغ (0 بايت) — فشل خفي في التنزيل"
  err "إن كان curl لديك نسخة Snap فهذا سببه المعروف؛ ثبّت wget: sudo apt install wget ثم أعد المحاولة"
  exit 1
fi
if command -v dpkg-deb >/dev/null 2>&1; then
  if ! dpkg-deb -I "$TMPDEB" >/dev/null 2>&1; then
    err "الملف المنزّل ليس حزمة .deb صالحة — أعد المحاولة (قد يكون التنزيل مقطوعاً)"
    exit 1
  fi
fi
if [ -n "$DEB_SHA" ]; then
  say "التحقق من بصمة SHA256…"
  ACTUAL=$(sha256sum "$TMPDEB" | cut -d' ' -f1)
  if [ "$ACTUAL" != "$DEB_SHA" ]; then
    err "البصمة غير مطابقة! المتوقعة: $DEB_SHA"
    err "الفعليـة:  $ACTUAL"
    err "لا يُثبَّت شيء — أعد المحاولة"
    exit 1
  fi
  say "البصمة مطابقة ✓"
else
  warn "التثبيت بلا تحقق بصمة (تعذر جلبها) — الحزمة من المصدر الرسمي"
fi

# ---------- 4) التثبيت ----------
export DEBIAN_FRONTEND=noninteractive
chmod 644 "$TMPDEB" 2>/dev/null || true
say "جارٍ التثبيت…"
APT_OK=0
if command -v apt-get >/dev/null 2>&1; then
  if apt-get install -y "$TMPDEB" </dev/null; then APT_OK=1; fi
elif command -v apt >/dev/null 2>&1; then
  if apt install -y "$TMPDEB" </dev/null; then APT_OK=1; fi
else
  err "هذا المثبّت لتوزيعات ديبيان/أوبونتو (apt). للتوزيعات الأخرى استخدم ملف AppImage من صفحة التنزيل."
  exit 1
fi
if [ "$APT_OK" != 1 ]; then
  warn "تعذر التثبيت مباشرة — تحديث فهارس الحزم وإعادة المحاولة…"
  if command -v apt-get >/dev/null 2>&1; then
    apt-get update </dev/null || true
    apt-get install -y "$TMPDEB" </dev/null && APT_OK=1 || true
  elif command -v apt >/dev/null 2>&1; then
    apt update </dev/null || true
    apt install -y "$TMPDEB" </dev/null && APT_OK=1 || true
  fi
fi
if [ "$APT_OK" != 1 ]; then
  warn "محاولة أخيرة: dpkg ثم إصلاح التبعيات…"
  dpkg -i "$TMPDEB" </dev/null || { command -v apt-get >/dev/null 2>&1 && apt-get -f install -y </dev/null; } || true
  if ! dpkg -s "$PKG_NAME" >/dev/null 2>&1; then
    err "فشل التثبيت — أعد تشغيل الأمر، وإن تكرر نفّذ يدوياً:"
    err "  wget -O /tmp/school.deb $DEB_URL"
    err "  sudo apt install /tmp/school.deb"
    exit 1
  fi
fi

# ---------- 5) التكامل مع سطح المكتب تلقائياً ----------
# (v2.3.6) درع الأمان: لو خرجت الحزمة بلا ملف .desktop نكتب واحداً بأنفسنا
# من مسار الملف التنفيذي الفعلي داخل الحزمة.
if [ ! -f "/usr/share/applications/$DESKTOP_FILE" ] && dpkg -s "$PKG_NAME" >/dev/null 2>&1; then
  warn "ملف قائمة التطبيقات مفقود من الحزمة — نكتبه الآن (درع الأمان)…"
  BIN_PATH="$(dpkg -L "$PKG_NAME" 2>/dev/null | grep -E "/opt/.*/school-pc-platform$" | head -1 || true)"
  if [ -n "$BIN_PATH" ] && [ -x "$BIN_PATH" ]; then
    cat > "/usr/share/applications/$DESKTOP_FILE" <<DESKTOP_EOF
[Desktop Entry]
Type=Application
Name=$APP_TITLE
Name[ar]=$APP_TITLE
GenericName=منظومة إدارة المدارس
Comment=منظومة مدرسية متكاملة — طلاب ومعلمون ورسوم وتقارير
Exec="$BIN_PATH" %U
Terminal=false
Icon=$DESKTOP_ICON
StartupWMClass=school-pc-platform
Categories=Education;
Keywords=School;Education;school-pc-platform;المدارس;منظومة المدارس;ليبيا;مدرسة;
DESKTOP_EOF
    chmod 644 "/usr/share/applications/$DESKTOP_FILE"
    say "كتبنا ملف قائمة التطبيقات بأنفسنا ✓ (درع الأمان)"
  fi
fi
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database /usr/share/applications 2>/dev/null || true

# نسخة للمستخدم في قائمة التطبيقات + اختصار سطح المكتب
SHORTCUT=""
MENU_COPIED=""
if [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != "root" ] && [ -f "/usr/share/applications/$DESKTOP_FILE" ]; then
  USER_HOME=$(getent passwd "$SUDO_USER" | cut -d: -f6)
  LOCAL_APPS="$USER_HOME/.local/share/applications"
  if mkdir -p "$LOCAL_APPS" 2>/dev/null && cp "/usr/share/applications/$DESKTOP_FILE" "$LOCAL_APPS/" 2>/dev/null; then
    chown -R "$SUDO_USER:" "$LOCAL_APPS/$DESKTOP_FILE" 2>/dev/null || true
    chmod 644 "$LOCAL_APPS/$DESKTOP_FILE" 2>/dev/null || true
    MENU_COPIED="1"
  fi
  update-desktop-database "$LOCAL_APPS" 2>/dev/null || true
  DESK_DIR=""
  if command -v xdg-user-dir >/dev/null 2>&1; then
    DESK_DIR=$(sudo -u "$SUDO_USER" xdg-user-dir DESKTOP 2>/dev/null || true)
  fi
  if [ -z "$DESK_DIR" ] || [ ! -d "$DESK_DIR" ]; then DESK_DIR="$USER_HOME/Desktop"; fi
  if [ ! -d "$DESK_DIR" ] && [ -d "$USER_HOME/سطح المكتب" ]; then DESK_DIR="$USER_HOME/سطح المكتب"; fi
  if [ -d "$DESK_DIR" ]; then
    if cp "/usr/share/applications/$DESKTOP_FILE" "$DESK_DIR/" 2>/dev/null; then
      chown "$SUDO_USER:" "$DESK_DIR/$DESKTOP_FILE" 2>/dev/null || true
      chmod 755 "$DESK_DIR/$DESKTOP_FILE" 2>/dev/null || true
      sudo -u "$SUDO_USER" gio set "$DESK_DIR/$DESKTOP_FILE" metadata::trusted true 2>/dev/null || true
      SHORTCUT="$DESK_DIR"
    fi
  fi
fi

INSTALLED_VERSION=$(dpkg-query -W -f='${Version}' "$PKG_NAME" 2>/dev/null || true)
say ""
say "=== تم التثبيت بنجاح ✓ (النسخة ${INSTALLED_VERSION:-مجهولة}) ==="
if [ -n "$MENU_COPIED" ]; then
  say "التطبيق في قائمة التطبيقات ✓ — ابحث بـ school أو «المدارس» (داخل تصنيف Education)"
fi
if [ -n "$SHORTCUT" ]; then
  say "وضعنا لك اختصاراً على سطح المكتب ✓ (جاهز للنقر فوراً)"
fi
say "عند أول تشغيل يظهر معالج الإعداد تلقائياً: أنشئوا حساب المدير واملأوا بيانات المدرسة ثم فعّلوا الترخيص"
say "للتحديث مستقبلاً: أعد تشغيل نفس أمر التثبيت"
say "للتحديث مع بدء نظيف تماماً: أضف --fresh بعد الأمر (يمسح بيانات الجهاز فقط)"
say "للإزالة لاحقاً: sudo apt remove $PKG_NAME"
