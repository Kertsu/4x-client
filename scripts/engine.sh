# shellcheck shell=bash
# For the scripts that start the real engine. They read it with `source`.

# Sets `engine` to the full path of the 4x-engine folder in $1. It needs a build of the version to
# run, and nothing in it is changed.
find_engine() {
    engine=$(cd "${1:?the 4x-engine folder is missing}" && pwd)
    if [[ ! -f "$engine/modules/bootstrap/dist/index.js" ]]; then
        echo "$engine has no build. Run pnpm install && pnpm build there first." >&2
        exit 1
    fi
}

# Starts an empty database in Docker, which is gone when the script ends. Sets DATABASE_URL to it.
start_database() {
    local container
    container=$(docker run --detach --rm --env POSTGRES_PASSWORD=local \
        --publish 127.0.0.1::5432 postgres:17-alpine)
    # shellcheck disable=SC2064 # The name is known now and not any more at the end.
    trap "docker stop --time 0 $container > /dev/null" EXIT

    until docker exec "$container" pg_isready --quiet --host 127.0.0.1; do
        sleep 0.2
    done
    DATABASE_URL="postgres://postgres:local@$(docker port "$container" 5432/tcp)/postgres"
    export DATABASE_URL
}
