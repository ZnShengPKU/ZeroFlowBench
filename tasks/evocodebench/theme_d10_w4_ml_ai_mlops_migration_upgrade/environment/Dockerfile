FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
    jq \
    python3 \
    procps \
    netcat-openbsd \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Install the exact upstream Go version from the official image.
COPY --from=public.ecr.aws/docker/library/golang:1.22.12 /usr/local/go /usr/local/go
ENV PATH="/usr/local/go/bin:/root/go/bin:${PATH}"
ENV GOPATH="/root/go"

WORKDIR /app

# Copy the legacy project into the container
COPY project/ /app/

# Ensure data directories exist
RUN mkdir -p /app/data/registry /app/data/experiments /app/data/models

# Verify the project compiles
RUN cd /app && go build -o /usr/local/bin/gomlops .
