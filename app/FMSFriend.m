#import "FMSFriend.h"
#import <dlfcn.h>
#import <objc/runtime.h>
#import <ptrauth.h>

typedef struct { uintptr_t words[2]; } FMSSwiftString;
typedef struct { const void *type; size_t state; } FMSSwiftType;

#define SWIFT __attribute__((swiftcall))
#define SWIFT_SELF __attribute__((swift_context))

static void *FMSVariable(id owner, const char *name) {
    Ivar variable = owner ? class_getInstanceVariable(object_getClass(owner), name) : NULL;
    return variable ? (uint8_t *)(__bridge void *)owner + ivar_getOffset(variable) : NULL;
}

id FMSObjectIn(id owner, const char *name) {
    void *variable = FMSVariable(owner, name);
    return variable ? *(__unsafe_unretained id *)variable : nil;
}

static NSString *FMSBridge(FMSSwiftString string) {
    static SWIFT CFStringRef (*bridge)(uintptr_t, uintptr_t);
    static dispatch_once_t once;
    dispatch_once(&once, ^{ bridge = dlsym(RTLD_DEFAULT, "$sSS10FoundationE19_bridgeToObjectiveCSo8NSStringCyF"); });
    if (!bridge || !string.words[1]) return nil;
    NSString *text = [(NSString *)CFBridgingRelease(bridge(string.words[0], string.words[1])) copy];
    return text.length ? text : nil;
}

NSString *FMSStringIn(id owner, const char *name) {
    FMSSwiftString *string = FMSVariable(owner, name);
    return string ? FMSBridge(*string) : nil;
}

static BOOL FMSIsNil(const void *optional, const void *type) {
    const void *const *table = ptrauth_strip(((const void *const *)type)[-1], ptrauth_key_process_independent_data);
    unsigned (*caseOf)(const void *, unsigned, const void *) = NULL;
    caseOf = (void *)ptrauth_sign_unauthenticated(ptrauth_strip(table[6], ptrauth_key_function_pointer), ptrauth_key_function_pointer, 0);
    return caseOf(optional, 1, type) != 0;
}

NSString *FMSFriendIDIn(id owner, const char *name) {
    static SWIFT FMSSwiftType (*friendType)(size_t);
    static SWIFT FMSSwiftString (*identifier)(SWIFT_SELF const void *);
    static void (*release)(uintptr_t);
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        friendType = dlsym(RTLD_DEFAULT, "$s7FMFCore9FMFFriendVMa");
        identifier = dlsym(RTLD_DEFAULT, "$s7FMFCore9FMFFriendV10identifierSSvg");
        release = dlsym(RTLD_DEFAULT, "swift_bridgeObjectRelease");
    });
    const void *person = FMSVariable(owner, name);
    if (!person || !friendType || !identifier || !release) return nil;
    const void *type = friendType(0).type;
    if (!type || FMSIsNil(person, type)) return nil;
    FMSSwiftString string = identifier(person);
    NSString *text = FMSBridge(string);
    release(string.words[1]);
    return text;
}
