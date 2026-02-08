HOST_UID := $(shell id -u)
HOST_GID := $(shell id -g)
HOST_USER := $(shell whoami)

COMPOSE_ENV = HOST_UID=$(HOST_UID) HOST_GID=$(HOST_GID) HOST_USER=$(HOST_USER)

NAME = claude-xvfb

.PHONY: up shell vnc logs reset

up:
	-$(COMPOSE_ENV) docker compose run --rm --build --service-ports --name $(NAME) claude

shell:
	docker exec -it $(NAME) bash

vnc:
	open http://localhost:6080/vnc.html

logs:
	docker exec $(NAME) cat ~/chromium.log

reset:
	docker volume rm docker-headless_chromium-data
