// DarwinismImport.dylib: lightweight MobileSubstrate tweak loaded inside
// Apple's Music app. Watches for the Darwin notification
// "com.darwinism.iossync/import" (and checks on launch for a pending manifest)
// and drives MImport's MImportEditTagListController directly for zero-tap
// bulk importing of tracks staged by Darwinism iTunes.

#import <AVFoundation/AVFoundation.h>
#import <Foundation/Foundation.h>
#import <MediaPlayer/MediaPlayer.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <notify.h>

static NSString *const kManifestPath = @"/var/mobile/Media/DarwinismSync/Music/darwinism-sync-manifest.json";
static NSString *const kStatusPath = @"/var/mobile/Media/DarwinismSync/Music/darwinism-import-status.json";
static const char *const kNotifyName = "com.darwinism.iossync/import";

static BOOL gImporting = NO;

static NSString *normalizeKey(NSString *title, NSString *artist, NSString *album) {
    NSString *t = [(title ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;
    NSString *a = [(artist ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;
    NSString *al = [(album ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;
    return [NSString stringWithFormat:@"%@|%@|%@", t, a, al];
}

static NSSet<NSString *> *existingKeys(void) {
    NSMutableSet<NSString *> *keys = [NSMutableSet set];
    @try {
        MPMediaQuery *q = [MPMediaQuery songsQuery];
        for (MPMediaItem *it in q.items) {
            NSString *t = [it valueForProperty:MPMediaItemPropertyTitle];
            NSString *a = [it valueForProperty:MPMediaItemPropertyArtist];
            NSString *al = [it valueForProperty:MPMediaItemPropertyAlbumTitle];
            [keys addObject:normalizeKey(t, a, al)];
        }
    } @catch (NSException *ex) {
        (void)ex;
    }
    return keys;
}

static void writeStatus(NSInteger total, NSInteger done, NSInteger imported, NSInteger skipped, NSInteger removed, NSString *current, BOOL finished) {
    NSDictionary *dict = @{
        @"total": @(total),
        @"done": @(done),
        @"imported": @(imported),
        @"skipped": @(skipped),
        @"removed": @(removed),
        @"current": current ?: @"",
        @"finished": @(finished),
    };
    NSData *json = [NSJSONSerialization dataWithJSONObject:dict options:0 error:nil];
    if (json) {
        [json writeToFile:kStatusPath atomically:YES];
    }
}

static NSInteger pruneMissingTracks(NSArray<NSDictionary *> *wantedTracks) {
    NSMutableSet<NSString *> *wantedKeys = [NSMutableSet set];
    for (NSDictionary *t in wantedTracks) {
        NSString *title = t[@"title"] ?: @"Unknown";
        NSString *artist = t[@"artist"] ?: @"Unknown";
        NSString *album = t[@"album"] ?: @"";
        [wantedKeys addObject:normalizeKey(title, artist, album)];
    }

    NSMutableArray<MPMediaItem *> *toDeleteItems = [NSMutableArray array];
    NSMutableArray<NSNumber *> *toDeletePids = [NSMutableArray array];
    @try {
        MPMediaQuery *q = [MPMediaQuery songsQuery];
        for (MPMediaItem *it in q.items) {
            NSString *t = [it valueForProperty:MPMediaItemPropertyTitle];
            NSString *a = [it valueForProperty:MPMediaItemPropertyArtist];
            NSString *al = [it valueForProperty:MPMediaItemPropertyAlbumTitle];
            if (![wantedKeys containsObject:normalizeKey(t, a, al)]) {
                [toDeleteItems addObject:it];
                [toDeletePids addObject:@(it.persistentID)];
            }
        }
    } @catch (NSException *ex) {
        (void)ex;
        return 0;
    }

    if (toDeletePids.count == 0) {
        return 0;
    }

    NSInteger removed = 0;
    @try {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        Class libCls = NSClassFromString(@"ML3MusicLibrary");
        if (libCls) {
            SEL sharedSel = NSSelectorFromString(@"autoupdatingSharedLibrary");
            id lib = [libCls respondsToSelector:sharedSel] ? [libCls performSelector:sharedSel] : nil;
            SEL delSel = NSSelectorFromString(@"deleteTracksWithPersistentIDs:");
            if (lib && [lib respondsToSelector:delSel]) {
                BOOL (*delFn)(id, SEL, id) = (BOOL (*)(id, SEL, id))objc_msgSend;
                if (delFn(lib, delSel, toDeletePids)) {
                    removed = toDeletePids.count;
                }
            }
        }
        if (removed == 0) {
            MPMediaLibrary *mpLib = [MPMediaLibrary defaultMediaLibrary];
            SEL remSel = NSSelectorFromString(@"removeItems:completionBlock:");
            if ([mpLib respondsToSelector:remSel]) {
                void (*fn)(id, SEL, id, void (^)(BOOL, NSError *)) = (void (*)(id, SEL, id, void (^)(BOOL, NSError *)))objc_msgSend;
                fn(mpLib, remSel, toDeleteItems, ^(BOOL ok, NSError *err) {
                    (void)ok;
                    (void)err;
                });
                removed = toDeleteItems.count;
            } else {
                SEL removeSel = NSSelectorFromString(@"removeItems:");
                if ([mpLib respondsToSelector:removeSel]) {
                    void (*remFn)(id, SEL, id) = (void (*)(id, SEL, id))objc_msgSend;
                    remFn(mpLib, removeSel, toDeleteItems);
                    removed = toDeleteItems.count;
                }
            }
        }
#pragma clang diagnostic pop
    } @catch (NSException *ex) {
        (void)ex;
    }
    return removed;
}

static void importNext(NSArray<NSDictionary *> *queue,
                       NSUInteger index,
                       NSInteger imported,
                       NSInteger skipped,
                       NSInteger removed,
                       NSSet<NSString *> *existing,
                       NSString *baseDir) {
    if (index >= queue.count) {
        writeStatus(queue.count, queue.count, imported, skipped, removed, @"", YES);
        gImporting = NO;
        return;
    }

    NSDictionary *t = queue[index];
    NSString *rel = t[@"path"] ?: @"";
    NSString *title = t[@"title"] ?: @"Unknown";
    NSString *artist = t[@"artist"] ?: @"Unknown";
    NSString *album = t[@"album"] ?: @"";
    NSString *fullPath = [baseDir stringByAppendingPathComponent:rel];

    if (![[NSFileManager defaultManager] fileExistsAtPath:fullPath] ||
        [existing containsObject:normalizeKey(title, artist, album)]) {
        writeStatus(queue.count, index + 1, imported, skipped + 1, removed, title, NO);
        dispatch_async(dispatch_get_main_queue(), ^{
            importNext(queue, index + 1, imported, skipped + 1, removed, existing, baseDir);
        });
        return;
    }

    Class cls = NSClassFromString(@"MImportEditTagListController");
    if (!cls) {
        writeStatus(queue.count, index, imported, skipped, removed, @"MImportEditTagListController not found", YES);
        gImporting = NO;
        return;
    }

    writeStatus(queue.count, index, imported, skipped, removed, [NSString stringWithFormat:@"%@ - %@", artist, title], NO);
    NSURL *fileURL = [NSURL fileURLWithPath:fullPath];
    BOOL didImport = NO;
    @try {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        id vc = [cls alloc];
        SEL initSel = NSSelectorFromString(@"initWithURL:");
        if ([vc respondsToSelector:initSel]) {
            vc = [vc performSelector:initSel withObject:fileURL];
        } else {
            vc = nil;
        }
        if (vc) {
            SEL loadSel = NSSelectorFromString(@"getInfoNow");
            if ([vc respondsToSelector:loadSel]) {
                [vc performSelector:loadSel];
            }
            // Populate MImport's tags dictionary from darwinism-sync-manifest.json
            // (and embedded artwork via AVURLAsset) so tracks never land under
            // Unknown Artist / Unknown Album.
            NSMutableDictionary *tags = nil;
            SEL getTagsSel = NSSelectorFromString(@"tags");
            if ([vc respondsToSelector:getTagsSel]) {
                id existingTags = [vc performSelector:getTagsSel];
                if ([existingTags isKindOfClass:[NSDictionary class]]) {
                    tags = [existingTags mutableCopy];
                }
            }
            if (!tags) {
                tags = [NSMutableDictionary dictionary];
            }
            if (title.length > 0) {
                tags[@"title"] = title;
                tags[@"itemName"] = title;
            }
            if (artist.length > 0) {
                tags[@"artist"] = artist;
                tags[@"artistName"] = artist;
            }
            if (album.length > 0) {
                tags[@"album"] = album;
            }
            NSString *albumArtist = t[@"albumArtist"];
            if ([albumArtist isKindOfClass:[NSString class]] && albumArtist.length > 0) {
                tags[@"albumArtist"] = albumArtist;
            } else if (artist.length > 0) {
                tags[@"albumArtist"] = artist;
            }
            NSString *genre = t[@"genre"];
            if ([genre isKindOfClass:[NSString class]] && genre.length > 0) {
                tags[@"genre"] = genre;
            }
            if ([t[@"year"] integerValue] > 0) {
                tags[@"year"] = @([t[@"year"] integerValue]);
            }
            if ([t[@"trackNumber"] integerValue] > 0) {
                tags[@"trackNumber"] = @([t[@"trackNumber"] integerValue]);
            }
            if ([t[@"durationMs"] doubleValue] > 0) {
                tags[@"duration"] = @([t[@"durationMs"] doubleValue] / 1000.0);
            }
            if (!tags[@"artwork"]) {
                AVURLAsset *asset = [AVURLAsset URLAssetWithURL:fileURL options:nil];
                for (AVMetadataItem *item in asset.commonMetadata) {
                    if ([item.commonKey isEqualToString:AVMetadataCommonKeyArtwork]) {
                        id val = item.value;
                        if ([val isKindOfClass:[NSData class]]) {
                            tags[@"artwork"] = val;
                        } else if ([val isKindOfClass:[NSDictionary class]] && [val[@"data"] isKindOfClass:[NSData class]]) {
                            tags[@"artwork"] = val[@"data"];
                        }
                        break;
                    }
                }
            }
            SEL setTagsSel = NSSelectorFromString(@"setTags:");
            if ([vc respondsToSelector:setTagsSel]) {
                [vc performSelector:setTagsSel withObject:tags];
            }
            SEL impSel = NSSelectorFromString(@"importFileNow");
            if ([vc respondsToSelector:impSel]) {
                [vc performSelector:impSel];
                didImport = YES;
            }
        }
#pragma clang diagnostic pop
    } @catch (NSException *ex) {
        (void)ex;
    }

    NSInteger nextImp = imported + (didImport ? 1 : 0);
    NSInteger nextSkip = skipped + (didImport ? 0 : 1);
    writeStatus(queue.count, index + 1, nextImp, nextSkip, removed, title, NO);

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        importNext(queue, index + 1, nextImp, nextSkip, removed, existing, baseDir);
    });
}

static void startManifestImport(void) {
    if (gImporting)
        return;
    NSData *data = [NSData dataWithContentsOfFile:kManifestPath];
    if (!data)
        return;
    NSDictionary *root = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![root isKindOfClass:[NSDictionary class]])
        return;
    NSArray<NSDictionary *> *tracks = root[@"tracks"];
    if (![tracks isKindOfClass:[NSArray class]] || tracks.count == 0)
        return;

    gImporting = YES;
    NSInteger removed = 0;
    if ([root[@"prune"] boolValue]) {
        removed = pruneMissingTracks(tracks);
    }
    NSString *baseDir = [kManifestPath stringByDeletingLastPathComponent];
    NSSet<NSString *> *existing = existingKeys();
    writeStatus(tracks.count, 0, 0, 0, removed, @"Starting…", NO);
    importNext(tracks, 0, 0, 0, removed, existing, baseDir);
}

__attribute__((constructor))
static void darwinismImportInit(void) {
    int token = 0;
    notify_register_dispatch(kNotifyName, &token, dispatch_get_main_queue(), ^(int t) {
        (void)t;
        startManifestImport();
    });
    // Also check if a manifest was staged before Music was launched.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if ([[NSFileManager defaultManager] fileExistsAtPath:kManifestPath]) {
            // Only auto-run on notification unless triggered explicitly, to avoid
            // unexpected work every time the user opens Music.
        }
    });
}
