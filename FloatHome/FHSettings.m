#import "FHSettings.h"
#import "FHRuntime.h"

static UIWindow *FHSettingsWindow;
static UIWindow *FHPreviousKeyWindow;

@interface FHSettings (Private)
+ (void)dismiss;
@end

@interface FHSettingsController : UITableViewController
@property (nonatomic, copy, nullable) void (^onClose)(void);
@end

@implementation FHSettingsController

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"FloatHome";
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 60.0;
    self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;

    UIBarButtonItem *done = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                                         target:self
                                                                         action:@selector(closeTapped:)];
    self.navigationItem.rightBarButtonItem = done;
}

- (void)closeTapped:(id)sender {
    if (self.onClose) {
        self.onClose();
    }
}

#pragma mark Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 1 : 3;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 1 ? @"关于" : nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section != 0) {
        return nil;
    }
    return @"关闭后小白点会缩小为设置入口点，长按仍可重新打开本页；"
           @"LiveContainer 原生多任务快捷栏与窗口栏同时恢复。";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"FloatHomeSwitchCell"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                          reuseIdentifier:@"FloatHomeSwitchCell"];
            UISwitch *toggle = [[UISwitch alloc] initWithFrame:CGRectZero];
            toggle.onTintColor = UIColor.systemBlueColor;
            [toggle addTarget:self
                       action:@selector(toggleChanged:)
             forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
        }
        cell.textLabel.text = @"启用 FloatHome";
        cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        cell.textLabel.textColor = UIColor.labelColor;
        cell.textLabel.numberOfLines = 1;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *toggle = (UISwitch *)cell.accessoryView;
        if ([toggle isKindOfClass:UISwitch.class]) {
            toggle.on = FHPluginEnabled();
        }
        return cell;
    }

    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"FloatHomeInfoCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                      reuseIdentifier:@"FloatHomeInfoCell"];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    cell.textLabel.numberOfLines = 0;
    cell.textLabel.textColor = UIColor.secondaryLabelColor;
    cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];

    if (indexPath.row == 0) {
        cell.textLabel.text = [NSString stringWithFormat:@"版本 %@", FHPluginVersion];
        cell.textLabel.textColor = UIColor.labelColor;
        cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    } else if (indexPath.row == 1) {
        cell.textLabel.text = @"单击：退出容器并返回 LiveContainer\n"
                               "双击：展开运行中的 App 长条（图标切换，X 关闭）\n"
                               "长按：打开 FloatHome 设置\n"
                               "拖动：移动位置，松手后自动吸附屏幕边缘";
    } else {
        cell.textLabel.text = @"隐藏范围：多任务快捷栏与多任务窗口栏。\n"
                               "不会隐藏 LiveContainer 底部的源 / App / 模块 / 设置导航。";
    }
    return cell;
}

- (void)toggleChanged:(UISwitch *)sender {
    FHSetPluginEnabled(sender.isOn);
    [NSNotificationCenter.defaultCenter postNotificationName:FHSettingsDidChangeNotification
                                                      object:nil];
}

@end

@implementation FHSettings

+ (void)presentFromScene:(nullable UIWindowScene *)scene {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self presentFromScene:scene];
        });
        return;
    }
    if (!scene) {
        return;
    }
    if (FHSettingsWindow) {
        if (FHWindowSceneIsConnected(FHSettingsWindow.windowScene)) {
            [FHSettingsWindow makeKeyAndVisible];
            return;
        }
        // The previous window belonged to a scene that no longer exists.
        FHSettingsWindow.hidden = YES;
        FHSettingsWindow = nil;
        FHPreviousKeyWindow = nil;
    }

    FHSettingsController *controller = [[FHSettingsController alloc] init];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:controller];

    UIWindow *window = [[UIWindow alloc] initWithWindowScene:scene];
    window.frame = scene.coordinateSpace.bounds;
    window.windowLevel = UIWindowLevelNormal + 150.0;
    window.rootViewController = navigation;

    FHPreviousKeyWindow = scene.keyWindow ?: scene.windows.firstObject;
    FHSettingsWindow = window;
    controller.onClose = ^{
        [FHSettings dismiss];
    };

    [NSNotificationCenter.defaultCenter postNotificationName:FHSettingsWillOpenNotification object:nil];
    [window makeKeyAndVisible];
}

+ (void)dismiss {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self dismiss];
        });
        return;
    }
    if (!FHSettingsWindow) {
        return;
    }
    UIWindow *window = FHSettingsWindow;
    FHSettingsWindow = nil;
    window.hidden = YES;

    UIWindow *previous = FHPreviousKeyWindow;
    FHPreviousKeyWindow = nil;
    [previous makeKeyAndVisible];

    [NSNotificationCenter.defaultCenter postNotificationName:FHSettingsDidCloseNotification object:nil];
}

@end
