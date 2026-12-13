-include .env

PROMETHEUS_VERSION ?= v3.13.7
LOKI_VERSION ?= 3.7.11
ALLOY_VERSION ?= v1.22.0

check:
	docker compose config --quiet
	docker run --rm -v $(PWD)/prometheus:/etc/prometheus --entrypoint promtool \
	prom/prometheus:$(PROMETHEUS_VERSION) check config /etc/prometheus/prometheus.yml
	docker run --rm -v $(PWD)/loki:/etc/loki \
	grafana/loki:$(LOKI_VERSION) -config.file=/etc/loki/loki-config.yml -verify-config
	docker run --rm -v $(PWD)/alloy:/etc/alloy \
	grafana/alloy:$(ALLOY_VERSION) fmt /etc/alloy/config.alloy > /dev/null
	@echo "Toutes les configs sont valides"

up: check
	docker compose up -d

down:
	docker compose down

reload:
	curl -X POST localhost:9090/-/reload

.PHONY: check up down reload
