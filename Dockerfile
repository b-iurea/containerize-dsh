# syntax=docker/dockerfile:1

FROM node:24.22.3-bookworm-slim AS builder

WORKDIR /app
RUN apt-get update \
    && apt-get install -y --no-install-recommends git ca-certificates build-essential \
    && rm -rf /var/lib/apt/lists/*
RUN corepack enable && corepack prepare pnpm@11.28.5 --activate

ARG DSH_COMMIT=a27af8b2726eccfcbdbffc1c79b5100248bb81bc
RUN git clone https://github.com/deepseek-ai/deepseek-harness.git /app \
    && git -C /app checkout --detach "$DSH_COMMIT"
RUN pnpm install --frozen-lockfile && pnpm run build

FROM node:24.22.3-bookworm-slim AS runtime

ENV COREPACK_HOME=/opt/dsh/.corepack
RUN apt-get update \
    && apt-get install -y --no-install-recommends gosu ca-certificates \
    && rm -rf /var/lib/apt/lists/*
RUN corepack enable && corepack prepare pnpm@11.28.5 --activate

ENV DSH_HOME=/var/lib/dsh \
    DSH_AGENTS_HOME=/var/lib/dsh-agents \
    HOME=/home/dsh
WORKDIR /opt/dsh
COPY --from=builder /app /opt/dsh
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh \
    && mkdir -p /var/lib/dsh /var/lib/dsh-agents /workspace /home/dsh

ENTRYPOINT ["/entrypoint.sh"]
