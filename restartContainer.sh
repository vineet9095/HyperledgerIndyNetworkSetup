#!/bin/bash

echo "Checking for stopped/exited containers..."

# Get all stopped/exited container IDs
STOPPED_CONTAINERS=$(docker ps -a -f "status=exited" -f "status=dead" -f "status=created" -q)

if [ -z "$STOPPED_CONTAINERS" ]; then
    echo "No stopped or exited containers found."
    exit 0
fi

echo "Restarting stopped/exited containers..."

for c in $STOPPED_CONTAINERS; do
    NAME=$(docker inspect --format='{{.Name}}' $c | sed 's/\///')
    echo "↻ Restarting: $NAME ($c)"
    docker restart "$c" >/dev/null

    if [ $? -eq 0 ]; then
        echo " $NAME restarted successfully"
    else
        echo "Failed to restart $NAME"
    fi
done

echo "All stopped/exited containers restarted!"
