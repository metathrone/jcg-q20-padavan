SRC_NAME=wpa_supplicant

all:
	cp -f $(SRC_NAME)/.config.def $(SRC_NAME)/.config
	$(MAKE) -C $(SRC_NAME)

clean:
	$(MAKE) -C $(SRC_NAME) clean

romfs:
	$(ROMFSINST) $(SRC_NAME)/wpa_cli /usr/sbin/wpa_cli
	$(ROMFSINST) $(SRC_NAME)/wpa_passphrase /usr/sbin/wpa_passphrase
	$(ROMFSINST) $(SRC_NAME)/wpa_supplicant /usr/sbin/wpa_supplicant
