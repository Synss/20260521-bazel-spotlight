pandoc   := "pandoc"
src      := "main.md"
out      := "slides.html"
revealjs := "node_modules/reveal.js"

default: build

build: setup
    {{pandoc}} \
        --to revealjs \
        --standalone \
        --slide-level=3 \
        --filter pandoc-plantuml \
        -V revealjs-url={{revealjs}} \
        -V theme=simple \
        -V transition=none \
        -V slideNumber=true \
        --highlight-style=tango \
        --css custom.css \
        --include-after-body=section-toc.html \
        -o {{out}} {{src}}

[private]
build-live: setup
    {{pandoc}} \
        --to revealjs \
        --standalone \
        --slide-level=3 \
        --filter pandoc-plantuml \
        -V revealjs-url={{revealjs}} \
        -V theme=simple \
        -V transition=none \
        -V slideNumber=true \
        --highlight-style=tango \
        --css custom.css \
        --include-after-body=section-toc.html \
        --include-after-body=livereload.html \
        -o {{out}} {{src}}

setup:
    [ -d "{{revealjs}}" ] || pnpm add reveal.js@4

export := "slides-export.html"

export: setup
    {{pandoc}} \
        --to revealjs \
        --standalone \
        --embed-resources \
        --slide-level=3 \
        --filter pandoc-plantuml \
        -V revealjs-url=https://cdn.jsdelivr.net/npm/reveal.js@4 \
        -V theme=simple \
        -V transition=none \
        -V slideNumber=true \
        --highlight-style=tango \
        --css custom.css \
        --include-after-body=section-toc.html \
        -o {{export}} {{src}}

serve: build-live
    #!/usr/bin/env bash
    lsof -ti:8080 | xargs kill 2>/dev/null || true
    python3 -m http.server 8080 --directory . &
    SERVER_PID=$!
    trap "kill $SERVER_PID 2>/dev/null" EXIT
    sleep 1 && xdg-open http://localhost:8080/{{out}} &
    watchexec --watch {{src}} --watch custom.css -- just build-live

clean:
    rm -f {{out}}
    rm -rf plantuml-images/
