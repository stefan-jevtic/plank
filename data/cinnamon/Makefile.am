NULL =

EXTENSION_UUID = plank-bridge@launchpad.net

# Cinnamon looks for extensions in the "cinnamon" folder of all XDG_DATA_DIRS
bridgedir = $(datadir)/cinnamon/extensions/$(EXTENSION_UUID)
bridge_DATA = \
	$(EXTENSION_UUID)/extension.js \
	$(EXTENSION_UUID)/metadata.json \
	$(NULL)

EXTRA_DIST = \
	$(bridge_DATA) \
	$(NULL)
