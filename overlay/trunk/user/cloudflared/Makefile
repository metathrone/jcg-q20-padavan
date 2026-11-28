THISDIR = $(shell pwd)

all:

clean:

romfs:
	$(ROMFSINST) -S -p +x $(THISDIR)/cloudflared.sh /usr/bin/cloudflared.sh
	if [ -f $(THISDIR)/cloudflared ]; then \
		$(ROMFSINST) -S -p +x $(THISDIR)/cloudflared /usr/bin/cloudflared ; \
	fi
