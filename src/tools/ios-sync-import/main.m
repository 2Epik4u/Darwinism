// darwinism-import: scans Media/DarwinismSync/Music/darwinism-sync-manifest.json
// staged by Darwinism iTunes (via AFC) and imports tracks into the native
// Music/Videos library using MImport when available.
//
// Designed for minimal dependencies so it runs on iOS 5 through iOS 16+
// (both rootful and rootless jailbreaks, including meridianfix on iOS 10).

#import <Foundation/Foundation.h>
#import <MediaPlayer/MediaPlayer.h>
#include <dlfcn.h>
#include <notify.h>
#include <spawn.h>
#include <stdio.h>
#include <sys/wait.h>

extern char **environ;

static NSString *kDefaultManifestPath = @"/var/mobile/Media/DarwinismSync/Music/darwinism-sync-manifest.json";

static NSString *normalizeKey(NSString *title, NSString *artist, NSString *album) {
    NSString *t = [(title ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;
    NSString *a = [(artist ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;
    NSString *al = [(album ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;
    return [NSString stringWithFormat:@"%@|%@|%@", t, a, al];
}

static NSSet<NSString *> *existingLibraryKeys(void) {
    NSMutableSet<NSString *> *keys = [NSMutableSet set];
    @try {
        MPMediaQuery *query = [MPMediaQuery songsQuery];
        for (MPMediaItem *item in query.items) {
            NSString *t = [item valueForProperty:MPMediaItemPropertyTitle];
            NSString *a = [item valueForProperty:MPMediaItemPropertyArtist];
            NSString *al = [item valueForProperty:MPMediaItemPropertyAlbumTitle];
            [keys addObject:normalizeKey(t, a, al)];
        }
    } @catch (NSException *ex) {
        fprintf(stderr, "warning: could not query MPMediaLibrary (%s)\n", ex.reason.UTF8String);
    }
    return keys;
}

static void printUsage(void) {
    printf("Usage: darwinism-import [options]\n"
           "  --manifest <path>   Path to darwinism-sync-manifest.json\n"
           "                      (default: %s)\n"
           "  --batch             Zero-tap bulk import via DarwinismImport.dylib inside Music\n"
           "  --list              Print tracks found in the manifest and exit\n"
           "  --dry-run           Check duplicates & files without importing\n"
           "  --open-dir          Open the staging directory directly in MImport\n"
           "  --help              Show this help\n",
           kDefaultManifestPath.UTF8String);
}

static BOOL isMImportInstalled(void) {
    NSArray<NSString *> *candidates = @[
        @"/Library/MobileSubstrate/DynamicLibraries/MImport.dylib",
        @"/var/jb/Library/MobileSubstrate/DynamicLibraries/MImport.dylib",
        @"/Library/MobileSubstrate/DynamicLibraries/MImportKit.dylib",
        @"/var/jb/Library/MobileSubstrate/DynamicLibraries/MImportKit.dylib",
    ];
    for (NSString *path in candidates) {
        if ([[NSFileManager defaultManager] fileExistsAtPath:path]) {
            return YES;
        }
    }
    return NO;
}

static BOOL openURLFromCLI(NSURL *url) {
    if (!url)
        return NO;
    Class wsCls = NSClassFromString(@"LSApplicationWorkspace");
    if (!wsCls) {
        dlopen("/System/Library/Frameworks/MobileCoreServices.framework/MobileCoreServices", RTLD_LAZY);
        wsCls = NSClassFromString(@"LSApplicationWorkspace");
    }
    if (wsCls) {
        SEL defSel = NSSelectorFromString(@"defaultWorkspace");
        if ([wsCls respondsToSelector:defSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            id ws = [wsCls performSelector:defSel];
#pragma clang diagnostic pop
            if (ws) {
                SEL sensSel = NSSelectorFromString(@"openSensitiveURL:withOptions:");
                if ([ws respondsToSelector:sensSel]) {
                    BOOL ok = NO;
                    id opts = nil;
                    NSMethodSignature *sig = [ws methodSignatureForSelector:sensSel];
                    if (sig) {
                        NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
                        [inv setTarget:ws];
                        [inv setSelector:sensSel];
                        [inv setArgument:&url atIndex:2];
                        [inv setArgument:&opts atIndex:3];
                        [inv invoke];
                        [inv getReturnValue:&ok];
                    }
                    if (ok)
                        return YES;
                }
                SEL openSel = NSSelectorFromString(@"openURL:");
                if ([ws respondsToSelector:openSel]) {
                    BOOL ok = NO;
                    NSMethodSignature *sig = [ws methodSignatureForSelector:openSel];
                    if (sig) {
                        NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
                        [inv setTarget:ws];
                        [inv setSelector:openSel];
                        [inv setArgument:&url atIndex:2];
                        [inv invoke];
                        [inv getReturnValue:&ok];
                    }
                    if (ok)
                        return YES;
                }
            }
        }
    }
    // Fallback: invoke /usr/bin/uiopen (standard on jailbroken iOS 5-16+).
    const char *uiopen = "/usr/bin/uiopen";
    if (access(uiopen, X_OK) == 0) {
        pid_t pid = 0;
        const char *u = url.absoluteString.UTF8String;
        char *const argv[] = { (char *)uiopen, (char *)u, NULL };
        if (posix_spawn(&pid, uiopen, NULL, NULL, argv, environ) == 0) {
            int status = 0;
            waitpid(pid, &status, 0);
            return WIFEXITED(status) && WEXITSTATUS(status) == 0;
        }
    }
    return NO;
}

static BOOL importTrackViaMImport(NSString *fullPath, NSDictionary *meta) {
    (void)meta;
    // Verified live on iOS 10 meridianfix + disassembled from MImportKit.dylib:
    // MImport expects "file://<path>" encoded with URL-safe Base64
    // ('/' -> '_', '+' -> '-', '=' -> '.').
    NSString *fileURL = [fullPath hasPrefix:@"file://"] ? fullPath
                                                       : [NSString stringWithFormat:@"file://%@", fullPath];
    NSData *pathData = [fileURL dataUsingEncoding:NSUTF8StringEncoding];
    NSString *b64 = [pathData base64EncodedStringWithOptions:0];
    b64 = [b64 stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
    b64 = [b64 stringByReplacingOccurrencesOfString:@"+" withString:@"-"];
    b64 = [b64 stringByReplacingOccurrencesOfString:@"=" withString:@"."];
    NSString *urlStr = [NSString stringWithFormat:@"music:///mimport?pathBase=%@", b64];
    NSURL *url = [NSURL URLWithString:urlStr];
    return openURLFromCLI(url);
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSString *manifestPath = kDefaultManifestPath;
        BOOL listOnly = NO;
        BOOL dryRun = NO;
        BOOL openDir = NO;
        BOOL batchMode = NO;

        for (int i = 1; i < argc; ++i) {
            if (strcmp(argv[i], "--help") == 0 || strcmp(argv[i], "-h") == 0) {
                printUsage();
                return 0;
            } else if (strcmp(argv[i], "--list") == 0) {
                listOnly = YES;
            } else if (strcmp(argv[i], "--dry-run") == 0) {
                dryRun = YES;
            } else if (strcmp(argv[i], "--open-dir") == 0) {
                openDir = YES;
            } else if (strcmp(argv[i], "--batch") == 0) {
                batchMode = YES;
            } else if (strcmp(argv[i], "--manifest") == 0 && i + 1 < argc) {
                manifestPath = [NSString stringWithUTF8String:argv[++i]];
            }
        }

        if (batchMode) {
            NSString *statusPath = [[manifestPath stringByDeletingLastPathComponent]
                stringByAppendingPathComponent:@"darwinism-import-status.json"];
            [[NSFileManager defaultManager] removeItemAtPath:statusPath error:nil];
            // Wake Music so DarwinismImport.dylib is loaded, then notify it.
            openURLFromCLI([NSURL URLWithString:@"music://"]);
            sleep(2);
            notify_post("com.darwinism.iossync/import");
            printf("Triggered zero-tap batch import in Music.\n");
            for (int i = 0; i < 6; ++i) {
                usleep(500000);
                NSData *st = [NSData dataWithContentsOfFile:statusPath];
                if (st) {
                    NSDictionary *d = [NSJSONSerialization JSONObjectWithData:st options:0 error:nil];
                    if ([d isKindOfClass:[NSDictionary class]]) {
                        printf("Status: %ld/%ld (imported=%ld, skipped=%ld) %s\n",
                               (long)[d[@"done"] integerValue],
                               (long)[d[@"total"] integerValue],
                               (long)[d[@"imported"] integerValue],
                               (long)[d[@"skipped"] integerValue],
                               [(d[@"current"] ?: @"") UTF8String]);
                        if ([d[@"finished"] boolValue])
                            return 0;
                    }
                }
            }
            return 0;
        }

        if (openDir) {
            NSString *dir = [manifestPath stringByDeletingLastPathComponent];
            if (!isMImportInstalled()) {
                fprintf(stderr, "MImport is not installed.\n");
                return 1;
            }
            if (!importTrackViaMImport(dir, nil)) {
                fprintf(stderr, "Failed to open %s in MImport.\n", dir.UTF8String);
                return 1;
            }
            printf("Opened %s in MImport.\n", dir.UTF8String);
            return 0;
        }

        NSFileManager *fm = [NSFileManager defaultManager];
        if (![fm fileExistsAtPath:manifestPath]) {
            fprintf(stderr, "Manifest not found: %s\n", manifestPath.UTF8String);
            fprintf(stderr, "Sync from Darwinism iTunes with 'Stage in Media/DarwinismSync/Music for Jailbreak MImport' checked first.\n");
            return 1;
        }

        NSError *err = nil;
        NSData *data = [NSData dataWithContentsOfFile:manifestPath options:0 error:&err];
        if (!data) {
            fprintf(stderr, "Failed to read manifest: %s\n", err.localizedDescription.UTF8String);
            return 1;
        }
        NSDictionary *root = [NSJSONSerialization JSONObjectWithData:data options:0 error:&err];
        if (![root isKindOfClass:[NSDictionary class]]) {
            fprintf(stderr, "Invalid manifest JSON: %s\n", err.localizedDescription.UTF8String);
            return 1;
        }

        NSArray<NSDictionary *> *tracks = root[@"tracks"];
        if (![tracks isKindOfClass:[NSArray class]] || tracks.count == 0) {
            printf("No tracks in manifest.\n");
            return 0;
        }

        NSString *baseDir = [manifestPath stringByDeletingLastPathComponent];
        NSSet<NSString *> *existing = existingLibraryKeys();
        BOOL hasMImport = (!listOnly && !dryRun) ? isMImportInstalled() : NO;

        int imported = 0, skipped = 0, missing = 0, pending = 0;
        for (NSDictionary *t in tracks) {
            if (![t isKindOfClass:[NSDictionary class]])
                continue;
            NSString *rel = t[@"path"];
            NSString *title = t[@"title"] ?: @"Unknown";
            NSString *artist = t[@"artist"] ?: @"Unknown";
            NSString *album = t[@"album"] ?: @"";
            NSString *fullPath = [baseDir stringByAppendingPathComponent:rel ?: @""];

            if (![fm fileExistsAtPath:fullPath]) {
                printf("  [missing]  %s - %s (%s)\n", artist.UTF8String, title.UTF8String, rel.UTF8String);
                ++missing;
                continue;
            }
            if (listOnly) {
                printf("  %s - %s [%s]\n", artist.UTF8String, title.UTF8String, album.UTF8String);
                continue;
            }
            if ([existing containsObject:normalizeKey(title, artist, album)]) {
                printf("  [skip]     %s - %s (already in library)\n", artist.UTF8String, title.UTF8String);
                ++skipped;
                continue;
            }
            if (dryRun) {
                printf("  [would add] %s - %s\n", artist.UTF8String, title.UTF8String);
                ++pending;
                continue;
            }
            if (hasMImport && importTrackViaMImport(fullPath, t)) {
                printf("  [imported] %s - %s\n", artist.UTF8String, title.UTF8String);
                ++imported;
            } else {
                printf("  [staged]   %s - %s -> %s\n", artist.UTF8String, title.UTF8String, fullPath.UTF8String);
                ++pending;
            }
        }

        if (listOnly) {
            printf("Total in manifest: %lu\n", (unsigned long)tracks.count);
        } else {
            printf("Done: %d imported, %d skipped, %d missing, %d pending.\n",
                   imported, skipped, missing, pending);
            if (pending > 0 && !dryRun && !hasMImport) {
                printf("Note: MImport was not detected; install MImport to import directly into Music/Videos.\n");
            }
        }
    }
    return 0;
}
