#!/bin/sh
# Same Tailwind config and tokens as the page. Needs apps/web/node_modules (or TAILWIND=<path to the tailwindcss binary>).
cd "$(dirname "$0")" || exit 1
WEB=../../../../apps/web
"${TAILWIND:-$WEB/node_modules/.bin/tailwindcss}" -c $WEB/tailwind.config.ts -i $WEB/src/app/globals.css --content ./index.html -o tailwind.css --minify
