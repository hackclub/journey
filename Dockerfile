# syntax=docker/dockerfile:1
# check=error=true

# Production image for Kamal. Build on the Docker Hardened Images ruby dev
# variant, then copy the app onto the matching shell-less runtime image.
#
# docker build -t journey .
# docker run -d -p 80:80 -e RAILS_MASTER_KEY=<value from config/master.key> --name journey journey

ARG RUBY_VERSION=4.0.10

FROM dhi.io/ruby:${RUBY_VERSION}-debian13-dev AS build

RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y \
      build-essential \
      ffmpeg \
      git \
      libpq-dev \
      libvips42t64 \
      libyaml-dev \
      pkg-config \
      postgresql-client \
    && rm -rf /var/lib/apt/lists /var/cache/apt/archives

WORKDIR /rails

ENV RAILS_ENV="production" \
    BUNDLE_DEPLOYMENT="1" \
    BUNDLE_PATH="/usr/local/bundle" \
    BUNDLE_WITHOUT="development" \
    RAILS_SERVE_STATIC_FILES="true" \
    RAILS_LOG_TO_STDOUT="true"

COPY Gemfile Gemfile.lock ./
RUN bundle install && \
    rm -rf ~/.bundle/ "${BUNDLE_PATH}"/ruby/*/cache "${BUNDLE_PATH}"/ruby/*/bundler/gems/*/.git && \
    bundle exec bootsnap precompile --gemfile

COPY . .

RUN bundle exec bootsnap precompile app/ lib/ && \
    SECRET_KEY_BASE_DUMMY=1 ./bin/rails assets:precompile

# Binaries and shared libraries the runtime image does not ship. They are
# placed on /usr/local, which that image already searches.
RUN bash <<'EOF'
set -euo pipefail
mkdir -p /runtime/bin /runtime/lib
cp -a "$(command -v ffmpeg)" "$(command -v ffprobe)" /runtime/bin/
psql_bin=$(find /usr/lib/postgresql -type f -name psql | sort -V | tail -n 1)
if [ -z "$psql_bin" ]; then
  echo "psql binary not found" >&2
  exit 1
fi
cp -a "$psql_bin" /runtime/bin/psql

copy_lib() {
  src="$1"
  [ -e "$src" ] || return 0
  real=$(readlink -f "$src")
  [ -f "$real" ] || return 0
  # ldd of a library we already staged resolves its deps back into /runtime/lib.
  [ "$(dirname "$real")" = "/runtime/lib" ] && return 0
  base=$(basename "$real")
  dest="/runtime/lib/$base"
  if [ -e "$dest" ] && [ "$real" = "$(readlink -f "$dest")" ]; then
    return 0
  fi
  cp -a "$real" "$dest"
  linkname=$(basename "$src")
  if [ "$linkname" != "$base" ]; then
    ln -sfn "$base" "/runtime/lib/$linkname"
  fi
}

collect() {
  f="$1"
  [ -f "$f" ] || return 0
  case " $collected " in
    *" $f "*) return 0 ;;
  esac
  collected="$collected $f"
  while read -r dep; do
    [ -n "$dep" ] || continue
    case "$(basename "$dep")" in
      linux-vdso.so*|ld-linux*.so*|libc.so*|libm.so*|libdl.so*|libpthread.so*|librt.so*|libresolv.so*|libnss_*.so*)
        continue ;;
    esac
    copy_lib "$dep"
    collect "$dep"
  done < <(ldd "$f" 2>/dev/null | awk '/=> \// {print $3}')
}

collected=""
while read -r lib; do
  copy_lib "$lib"
  collect "$lib"
done < <(find /usr/lib \( -name 'libvips.so*' -o -name 'libpq.so*' \))

while read -r so; do
  collect "$so"
done < <(find /usr/lib -path '*/vips-modules-*/*' -name '*.so*')

while read -r dir; do
  cp -a "$dir" /runtime/lib/
done < <(find /usr/lib -type d -name 'vips-modules-*')

collect /runtime/bin/ffmpeg
collect /runtime/bin/ffprobe
collect /runtime/bin/psql

while read -r f; do
  magic=$(od -An -N4 -t x1 "$f" 2>/dev/null | tr -d ' \n' || true)
  [ "$magic" = "7f454c46" ] || continue
  collect "$f"
done < <(find /usr/local/bundle -type f)
EOF

FROM dhi.io/ruby:${RUBY_VERSION}-debian13

USER root

WORKDIR /rails

ENV RAILS_ENV="production" \
    BUNDLE_DEPLOYMENT="1" \
    BUNDLE_PATH="/usr/local/bundle" \
    BUNDLE_WITHOUT="development" \
    RAILS_SERVE_STATIC_FILES="true" \
    RAILS_LOG_TO_STDOUT="true" \
    HTTP_PORT="8080"

COPY --from=build /runtime/bin/ /usr/local/bin/
COPY --from=build /runtime/lib/ /usr/local/lib/
# Binstubs use #!/usr/bin/env. The runtime image has no shell and no env.
COPY --from=build /usr/bin/env /usr/bin/env
# Rails expects the system zoneinfo database. The runtime image does not ship it.
COPY --from=build /usr/share/zoneinfo /usr/share/zoneinfo
COPY --from=build --chown=65532:65532 /usr/local/bundle /usr/local/bundle
COPY --from=build --chown=65532:65532 /rails /rails

USER 65532:65532

ENTRYPOINT ["ruby", "/rails/bin/docker-entrypoint.rb"]

EXPOSE 8080
CMD ["./bin/thrust", "./bin/rails", "server"]
