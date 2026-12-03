#import "Testing.h"
#import <Foundation/NSAutoreleasePool.h>
#import <Foundation/NSString.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSCharacterSet.h>
#import <Foundation/NSException.h>

int
main()
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];

  START_SET("componentsSeparatedByCharactersInSet:")
  NSCharacterSet *sep;
  NSCharacterSet *ws;

  sep = [NSCharacterSet characterSetWithCharactersInString:@",;"];
  ws = [NSCharacterSet whitespaceCharacterSet];

  PASS_EQUAL([@"a,b;c" componentsSeparatedByCharactersInSet:sep],
             ([NSArray arrayWithObjects:@"a", @"b", @"c", nil]),
             "splits on every character in the set")

  PASS_EQUAL([@"a,,b" componentsSeparatedByCharactersInSet:sep],
             ([NSArray arrayWithObjects:@"a", @"", @"b", nil]),
             "adjacent separators produce an empty component")

  PASS_EQUAL([@"a,;;,b" componentsSeparatedByCharactersInSet:sep],
             ([NSArray arrayWithObjects:@"a", @"", @"", @"", @"b", nil]),
             "adjacent separators produce an empty component")

  PASS_EQUAL([@",a;" componentsSeparatedByCharactersInSet:sep],
             ([NSArray arrayWithObjects:@"", @"a", @"", nil]),
             "leading and trailing separators produce empty components")

  PASS_EQUAL([@"abc" componentsSeparatedByCharactersInSet:sep],
             ([NSArray arrayWithObject:@"abc"]),
             "string without separators returns the whole string")

  PASS_EQUAL([@"" componentsSeparatedByCharactersInSet:sep],
             ([NSArray arrayWithObject:@""]),
             "empty string returns a single empty component")

  PASS_EQUAL([@"one two\tthree" componentsSeparatedByCharactersInSet:ws],
             ([NSArray arrayWithObjects:@"one", @"two", @"three", nil]),
             "splits on a predefined character set (whitespace)")

  PASS_EXCEPTION([@"a" componentsSeparatedByCharactersInSet:nil];
                 , NSInvalidArgumentException,
                 "nil separator raises NSInvalidArgumentException")
  END_SET("componentsSeparatedByCharactersInSet:")

  [arp release];
  return 0;
}
