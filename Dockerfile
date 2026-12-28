FROM swift:6.4
RUN apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
  libgtk-4-dev libssl-dev libunistring-dev libsqlite3-dev libxml2-dev libadwaita-1-dev libsecret-1-dev cmake ninja-build pkg-config xvfb x11-apps xdotool imagemagick dbus-x11 gnome-keyring \
  adwaita-icon-theme fonts-dejavu-core fonts-noto-color-emoji at-spi2-core python3 >/dev/null
