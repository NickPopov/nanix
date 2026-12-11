CC ?= cc
CFLAGS ?= -O2
CFLAGS += -Wall -Wextra
LDFLAGS += -static

build/proctool: src/proctool.c Makefile
	mkdir -p build
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ $<

.PHONY: clean
clean:
	rm -f build/proctool
