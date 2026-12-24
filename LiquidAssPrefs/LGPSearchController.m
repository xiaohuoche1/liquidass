#import "LGPSearchController.h"
#import "LGPrefsDataSupport.h"
#import "LGPrefsUIHelpers.h"

@interface LGPSearchController () <UISearchResultsUpdating>
@property (nonatomic, copy) NSArray<NSDictionary *> *lg_allItems;
@property (nonatomic, strong) UISearchController *lg_searchController;
@end

@implementation LGPSearchController

- (instancetype)init {
    self = [super initWithTitle:LGLocalized(@"prefs.search.title")
                       subtitle:LGLocalized(@"prefs.search.subtitle")
                      tintColor:[UIColor systemTealColor]
                     identifier:@""
                          items:@[]];
    if (self) {
        _lg_allItems = [LGAllConfigurableItems() copy];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    UISearchController *search = [[UISearchController alloc] initWithSearchResultsController:nil];
    search.searchResultsUpdater = self;
    search.obscuresBackgroundDuringPresentation = NO;
    search.hidesNavigationBarDuringPresentation = NO;
    search.searchBar.placeholder = LGLocalized(@"prefs.search.placeholder");
    search.searchBar.returnKeyType = UIReturnKeySearch;
    self.lg_searchController = search;
    self.navigationItem.searchController = search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (@available(iOS 13.0, *)) {
        if (!self.lg_searchController.isActive) {
            [self.lg_searchController.searchBar becomeFirstResponder];
        }
    }
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    NSString *query = searchController.searchBar.text ?: @"";
    query = [query stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!query.length) {
        [self setSurfaceItems:@[]];
        return;
    }

    NSMutableArray<NSDictionary *> *matches = [NSMutableArray array];
    for (NSDictionary *item in self.lg_allItems) {
        NSString *type = item[@"type"];
        if (![type isEqualToString:@"switch"] &&
            ![type isEqualToString:@"slider"] &&
            ![type isEqualToString:@"menu"] &&
            ![type isEqualToString:@"nav"] &&
            ![type isEqualToString:@"quality"]) continue;

        NSString *title = item[@"title"];
        NSString *subtitle = item[@"subtitle"];
        BOOL hit = [self lg_string:title contains:query] || [self lg_string:subtitle contains:query];
        if (hit) [matches addObject:item];
    }

    if (!matches.count) {
        [self setSurfaceItems:@[LGSectionSetting(LGLocalized(@"prefs.search.empty"), nil)]];
        return;
    }
    [self setSurfaceItems:matches];
}

- (BOOL)lg_string:(NSString *)string contains:(NSString *)query {
    if (!string.length || !query.length) return NO;
    NSRange range = [string rangeOfString:query
                                  options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch |
                                          NSWidthInsensitiveSearch];
    return range.location != NSNotFound;
}

@end
