GROWBOT_USER := growbot
GROWBOT_GROUP := growbot
GROWBOT_HOME := /opt/growbot
GROWBOT_SERVICE := /etc/systemd/system

.PHONY: install adduser update clean test

install: adduser update
	systemctl -f enable growbot.service;

adduser:
	useradd --system --user-group --create-home -K UMASK=0022 --home $(GROWBOT_HOME) $(GROWBOT_USER)

update:
	install -m 0755 growbot $(GROWBOT_HOME)
	install -m 0755 growbot-mojo $(GROWBOT_HOME)
	install -m 0644 growbot.service $(GROWBOT_SERVICE);
	install -m 0644 growbot-mojo.service $(GROWBOT_SERVICE);
# Remove the old copies first, so files deleted here don't stay installed.
	rm -rf $(GROWBOT_HOME)/lib $(GROWBOT_HOME)/public $(GROWBOT_HOME)/templates
	cp -R lib $(GROWBOT_HOME)
	cp -R public $(GROWBOT_HOME)
	cp -R templates $(GROWBOT_HOME)
	systemctl daemon-reload

clean:
	systemctl -f disable --now growbot.service growbot-mojo.service;
	rm -R $(GROWBOT_HOME)

test:
	prove -l t
