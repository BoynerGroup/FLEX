//
//  FLEXManager+NetworkErrors.m
//  FLEX
//
//  Created by Ata Etgi on 4.07.2026.
//  Copyright © 2026 FLEX Team. All rights reserved.
//

#import "FLEXManager+NetworkErrors.h"
#import "FLEXNetworkRecorder.h"
#import "FLEXNetworkTransaction.h"

static NSInteger FLEXStatusCode(FLEXHTTPTransaction *transaction) {
    if ([transaction.response isKindOfClass:[NSHTTPURLResponse class]]) {
        return ((NSHTTPURLResponse *)transaction.response).statusCode;
    }
    return 0;
}

@interface FLEXNetworkTransactionRecord ()
@property (nonatomic, readwrite, copy) NSString *requestID;
@property (nonatomic, readwrite) NSDate *startTime;
@property (nonatomic, readwrite) NSTimeInterval latency;
@property (nonatomic, readwrite) NSTimeInterval duration;
@property (nonatomic, readwrite) BOOL isComplete;
@property (nonatomic, readwrite, copy) NSString *method;
@property (nonatomic, readwrite, copy) NSString *urlString;
@property (nonatomic, readwrite, copy) NSDictionary<NSString *, NSString *> *requestHeaders;
@property (nonatomic, readwrite, copy, nullable) NSData *requestBody;
@property (nonatomic, readwrite) NSInteger statusCode;
@property (nonatomic, readwrite, copy) NSDictionary<NSString *, NSString *> *responseHeaders;
@property (nonatomic, readwrite, copy, nullable) NSString *MIMEType;
@property (nonatomic, readwrite, copy, nullable) NSData *responseBody;
@property (nonatomic, readwrite) int64_t receivedDataLength;
@property (nonatomic, readwrite, copy, nullable) NSString *errorDomain;
@property (nonatomic, readwrite) NSInteger errorCode;
@property (nonatomic, readwrite, copy, nullable) NSString *errorDescription;

+ (instancetype)recordWithTransaction:(FLEXHTTPTransaction *)transaction includesBodies:(BOOL)includesBodies;
@end

@implementation FLEXNetworkTransactionRecord

+ (instancetype)recordWithTransaction:(FLEXHTTPTransaction *)transaction includesBodies:(BOOL)includesBodies {
    FLEXNetworkTransactionRecord *record = [self new];
    record.requestID = transaction.requestID ?: @"";
    record.startTime = transaction.startTime ?: [NSDate date];
    record.latency = transaction.latency;
    record.duration = transaction.duration;
    record.isComplete = transaction.state == FLEXNetworkTransactionStateFinished
        || transaction.state == FLEXNetworkTransactionStateFailed;
    record.method = transaction.request.HTTPMethod ?: @"GET";
    record.urlString = transaction.request.URL.absoluteString ?: @"-";
    record.requestHeaders = transaction.request.allHTTPHeaderFields ?: @{};
    record.receivedDataLength = transaction.receivedDataLength;
    record.MIMEType = transaction.response.MIMEType;
    record.statusCode = FLEXStatusCode(transaction);
    record.responseHeaders = @{};
    if ([transaction.response isKindOfClass:[NSHTTPURLResponse class]]) {
        NSMutableDictionary<NSString *, NSString *> *headers = [NSMutableDictionary new];
        [((NSHTTPURLResponse *)transaction.response).allHeaderFields enumerateKeysAndObjectsUsingBlock:^(id key, id value, BOOL *stop) {
            headers[[key description]] = [value description];
        }];
        record.responseHeaders = headers;
    }
    if (includesBodies) {
        record.requestBody = transaction.cachedRequestBody;
        BOOL isRedirect = record.statusCode >= 300 && record.statusCode < 400;
        if (record.isComplete && !isRedirect) {
            record.responseBody = [FLEXNetworkRecorder.defaultRecorder cachedResponseBodyForTransaction:transaction];
        }
    }
    NSError *error = transaction.error;
    if (error != nil) {
        record.errorDomain = error.domain;
        record.errorCode = error.code;
        record.errorDescription = error.localizedDescription;
    }
    return record;
}

@end

@implementation FLEXNetworkErrorRecord
@end

@implementation FLEXManager (NetworkErrors)

- (NSArray<FLEXNetworkErrorRecord *> *)recentNetworkErrorsWithLimit:(NSUInteger)limit {
    NSMutableArray<FLEXNetworkErrorRecord *> *records = [NSMutableArray new];
    for (FLEXHTTPTransaction *transaction in FLEXNetworkRecorder.defaultRecorder.HTTPTransactions) {
        if (records.count >= limit) {
            break;
        }
        if (transaction.error == nil && FLEXStatusCode(transaction) < 400) {
            continue;
        }
        [records addObject:[FLEXNetworkErrorRecord recordWithTransaction:transaction includesBodies:NO]];
    }
    return records;
}

- (NSArray<FLEXNetworkTransactionRecord *> *)networkTransactionsStartedAfter:(NSDate *)date {
    NSMutableArray<FLEXNetworkTransactionRecord *> *records = [NSMutableArray new];
    for (FLEXHTTPTransaction *transaction in FLEXNetworkRecorder.defaultRecorder.HTTPTransactions.reverseObjectEnumerator) {
        if (transaction.startTime == nil || [transaction.startTime compare:date] == NSOrderedAscending) {
            continue;
        }
        [records addObject:[FLEXNetworkTransactionRecord recordWithTransaction:transaction includesBodies:YES]];
    }
    return records;
}

@end
