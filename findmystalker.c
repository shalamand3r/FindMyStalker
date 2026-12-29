
#include <dispatch/dispatch.h>
#include <notify.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int token;
    notify_register_dispatch("com.shalamand3r.findmystalker.test.reply", &token, dispatch_get_main_queue(), ^(int t) {
        (void)t;
        puts("FindMyStalker is running. Look for its notification.");
        exit(0);
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        puts("No answer. searchpartyd may not be running yet. Start it and try again:");
        puts("  sudo launchctl kickstart -k system/com.apple.icloud.searchpartyd");
        exit(1);
    });
    notify_post("com.shalamand3r.findmystalker.test");
    dispatch_main();
}
