#import <Foundation/Foundation.h>


FOUNDATION_EXPORT NSString *const FMSUnknownPerson;
FOUNDATION_EXPORT const NSTimeInterval FMSLookGap; // while someone keeps looking signals are never this far apart

#define FMSHistoryChanged "com.shalamand3r.findmystalker.history" // posted when the tweak has saved something for notify(3)

#define FMSFindApps "com.shalamand3r.findmystalker.find.apps"
#define FMSFindSharer "com.shalamand3r.findmystalker.find.sharer"
#define FMSFound "com.shalamand3r.findmystalker.found"
FOUNDATION_EXPORT BOOL FMSSaveFound(NSString *name, NSArray *found); // apps or sharer
FOUNDATION_EXPORT NSArray<NSDictionary *> *FMSReadFound(NSString *name); // without anything that isnt right

FOUNDATION_EXPORT NSString *FMSHistoryPath(void);
FOUNDATION_EXPORT NSArray<NSDictionary *> *FMSReadHistory(NSString *path); // newest first
FOUNDATION_EXPORT BOOL FMSAddLook(NSString *path, NSDictionary *look);
FOUNDATION_EXPORT BOOL FMSUpdateLook(NSString *path, NSString *lookID, NSDictionary *changes);
FOUNDATION_EXPORT BOOL FMSRemoveLook(NSString *path, NSString *lookID);
FOUNDATION_EXPORT BOOL FMSClearHistory(NSString *path);
FOUNDATION_EXPORT BOOL FMSForgetPlaces(NSString *path); // keeps the looks but not where they happened

FOUNDATION_EXPORT BOOL FMSAddServerIDs(NSString *path, NSDictionary<NSString *, NSString *> *serverIDs); // by lowercase handle no if nothing was missing

FOUNDATION_EXPORT BOOL FMSLookPlace(NSDictionary *look, double *latitude, double *longitude);
FOUNDATION_EXPORT NSTimeInterval FMSLookDuration(NSDictionary *look); // 0 when unknown
FOUNDATION_EXPORT BOOL FMSLookIsOpen(NSDictionary *look);  // they are still looking as far as anyone can tell
FOUNDATION_EXPORT BOOL FMSWithLock(NSString *path, BOOL (^work)(void)); // one process at a time not inside itself

FOUNDATION_EXPORT NSString *FMSHandleText(NSString *handle);

FOUNDATION_EXPORT NSArray<NSDictionary *> *FMSMergePeople(NSArray<NSDictionary *> *history);
