#import <Foundation/Foundation.h>

id FMSObjectIn(id owner, const char *variable);
NSString *FMSStringIn(id owner, const char *variable);   // a swift string
NSString *FMSFriendIDIn(id owner, const char *variable); // the server id of an optional fmfcore.fmffriend
