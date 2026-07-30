using System.Diagnostics;
using System.IO;
using System.Windows;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Forms = System.Windows.Forms;

namespace DesktopPet;

public partial class MainWindow : Window
{
    private readonly PetConfig _config;
    private readonly Dictionary<string, List<BitmapImage>> _frameSets = [];
    private readonly DispatcherTimer _movementTimer = new();
    private readonly DispatcherTimer _frameTimer = new();
    private readonly DispatcherTimer _speechTimer = new();
    private readonly DispatcherTimer _mischiefTimer = new();
    private readonly Stopwatch _clock = Stopwatch.StartNew();
    private readonly Random _random = new();
    private readonly Forms.NotifyIcon _trayIcon = new();

    private ActionSpec? _currentAction;
    private int _frameIndex;
    private long _lastTickMilliseconds;
    private double _horizontalSpeed = -70;
    private bool _paused;
    private bool _dragging;
    private bool _hasDragged;
    private int _clickCount;
    private System.Windows.Point _dragStartScreen;
    private double _dragStartLeft;
    private double _dragStartTop;
    private CancellationTokenSource? _sceneCancellation;
    private string? _activeScript;
    private int _bossHits;

    public MainWindow(PetConfig config)
    {
        _config = config;
        InitializeComponent();

        Title = config.DisplayName;
        var sizeFactor = config.DefaultSize switch
        {
            "small" => 0.79,
            "large" => 1.25,
            _ => 1.0
        };
        Width = config.Window.Width * sizeFactor;
        Height = config.Window.Height * sizeFactor;
        var workArea = SystemParameters.WorkArea;
        Left = workArea.Right - Width - 30;
        Top = workArea.Bottom - Height;

        LoadFrames();
        SetRole("idle");
        BuildTrayMenu();

        _movementTimer.Interval = TimeSpan.FromMilliseconds(33);
        _movementTimer.Tick += MovementTick;
        _frameTimer.Tick += FrameTick;
        _speechTimer.Tick += (_, _) =>
        {
            _speechTimer.Stop();
            SpeechBubble.Visibility = Visibility.Collapsed;
        };
        _mischiefTimer.Tick += (_, _) =>
        {
            _mischiefTimer.Stop();
            if (!_paused && !_dragging && _activeScript is null)
            {
                StartRandomMischief();
            }
            ScheduleMischief();
        };

        Loaded += (_, _) =>
        {
            _lastTickMilliseconds = _clock.ElapsedMilliseconds;
            _movementTimer.Start();
            ScheduleMischief();
            Say(_config.StartupPhrase, 3.0);
            Bounce(22);
            SetRole("run");
        };
        Closed += (_, _) => _trayIcon.Dispose();
        MouseLeftButtonDown += PetMouseDown;
        MouseMove += PetMouseMove;
        MouseLeftButtonUp += PetMouseUp;
        MouseRightButtonDown += (_, _) =>
            _trayIcon.ContextMenuStrip?.Show(Forms.Cursor.Position);
    }

    private void LoadFrames()
    {
        var resources = Path.Combine(AppContext.BaseDirectory, "Resources");
        foreach (var action in _config.Actions)
        {
            var frames = new List<BitmapImage>();
            var animated = Path.Combine(resources, "Actions", "Animated", action.Id);
            if (Directory.Exists(animated))
            {
                frames.AddRange(
                    Directory.GetFiles(animated, "frame-*.png")
                        .OrderBy(path => path)
                        .Take(240)
                        .Select(LoadBitmap)
                );
            }

            if (frames.Count == 0)
            {
                var staticPose = Path.Combine(resources, "Actions", $"{action.Id}.png");
                if (File.Exists(staticPose))
                {
                    frames.Add(LoadBitmap(staticPose));
                }
            }

            if (frames.Count == 0 && action.Role == "idle")
            {
                var character = Path.Combine(resources, _config.CharacterFile);
                if (File.Exists(character))
                {
                    frames.Add(LoadBitmap(character));
                }
            }

            if (frames.Count > 0)
            {
                _frameSets[action.Id] = frames;
            }
        }
    }

    private static BitmapImage LoadBitmap(string path)
    {
        using var stream = File.OpenRead(path);
        var image = new BitmapImage();
        image.BeginInit();
        image.CacheOption = BitmapCacheOption.OnLoad;
        image.StreamSource = stream;
        image.EndInit();
        image.Freeze();
        return image;
    }

    private void SetRole(string role)
    {
        var action = _config.ActionForRole(role);
        if (action is not null)
        {
            SetAction(action.Id);
        }
    }

    private void SetAction(string actionId)
    {
        var action = _config.Actions.FirstOrDefault(item => item.Id == actionId);
        if (
            action is null
            || !_frameSets.TryGetValue(action.Id, out var frames)
            || frames.Count == 0
        )
        {
            var idle = _config.ActionForRole("idle");
            if (
                idle is null
                || !_frameSets.TryGetValue(idle.Id, out frames)
                || frames.Count == 0
            )
            {
                return;
            }
            action = idle;
        }

        _currentAction = action;
        _frameIndex = 0;
        SpriteImage.Source = frames[0];
        _frameTimer.Stop();
        if (frames.Count > 1)
        {
            _frameTimer.Interval = TimeSpan.FromSeconds(action.FrameDuration);
            _frameTimer.Start();
        }
    }

    private void FrameTick(object? sender, EventArgs e)
    {
        if (
            _currentAction is null
            || !_frameSets.TryGetValue(_currentAction.Id, out var frames)
            || frames.Count < 2
        )
        {
            _frameTimer.Stop();
            return;
        }

        var next = _frameIndex + 1;
        if (next >= frames.Count)
        {
            if (!_currentAction.Loops)
            {
                _frameTimer.Stop();
                return;
            }
            next = 0;
        }
        _frameIndex = next;
        SpriteImage.Source = frames[_frameIndex];
    }

    private void MovementTick(object? sender, EventArgs e)
    {
        var now = _clock.ElapsedMilliseconds;
        var delta = Math.Min(0.08, (now - _lastTickMilliseconds) / 1000.0);
        _lastTickMilliseconds = now;
        if (_paused || _dragging || _activeScript is not null)
        {
            return;
        }

        var workArea = SystemParameters.WorkArea;
        Left += _horizontalSpeed * delta;
        Top = workArea.Bottom - Height;
        if (Left <= workArea.Left)
        {
            Left = workArea.Left;
            _horizontalSpeed = Math.Abs(_horizontalSpeed);
            Bounce(10);
        }
        else if (Left + Width >= workArea.Right)
        {
            Left = workArea.Right - Width;
            _horizontalSpeed = -Math.Abs(_horizontalSpeed);
            Bounce(10);
        }
        FacingTransform.ScaleX = _horizontalSpeed >= 0 ? 1 : -1;
        SetRole("run");
    }

    private void Say(string text, double seconds = 2.2)
    {
        SpeechText.Text = text;
        SpeechBubble.Visibility = Visibility.Visible;
        _speechTimer.Stop();
        _speechTimer.Interval = TimeSpan.FromSeconds(seconds);
        _speechTimer.Start();
    }

    private void ShowEffect(string text)
    {
        EffectText.Text = text;
        EffectBadge.Visibility = Visibility.Visible;
    }

    private void HideEffect()
    {
        EffectBadge.Visibility = Visibility.Collapsed;
    }

    private void Bounce(double height)
    {
        var animation = new DoubleAnimationUsingKeyFrames
        {
            Duration = TimeSpan.FromMilliseconds(580)
        };
        animation.KeyFrames.Add(
            new EasingDoubleKeyFrame(0, KeyTime.FromPercent(0))
        );
        animation.KeyFrames.Add(
            new EasingDoubleKeyFrame(-height, KeyTime.FromPercent(0.3))
        );
        animation.KeyFrames.Add(
            new EasingDoubleKeyFrame(0, KeyTime.FromPercent(0.58))
        );
        animation.KeyFrames.Add(
            new EasingDoubleKeyFrame(-height * 0.35, KeyTime.FromPercent(0.78))
        );
        animation.KeyFrames.Add(
            new EasingDoubleKeyFrame(0, KeyTime.FromPercent(1))
        );
        MotionTransform.BeginAnimation(
            System.Windows.Media.TranslateTransform.YProperty,
            animation
        );
    }

    private void PetMouseDown(object sender, MouseButtonEventArgs e)
    {
        _dragging = true;
        _hasDragged = false;
        _clickCount = e.ClickCount;
        _dragStartLeft = Left;
        _dragStartTop = Top;
        _dragStartScreen = PointToScreen(e.GetPosition(this));
        CaptureMouse();
    }

    private void PetMouseMove(object sender, System.Windows.Input.MouseEventArgs e)
    {
        if (!_dragging || e.LeftButton != MouseButtonState.Pressed)
        {
            return;
        }
        var current = PointToScreen(e.GetPosition(this));
        var dpi = VisualTreeHelper.GetDpi(this);
        var deltaX = (current.X - _dragStartScreen.X) / dpi.DpiScaleX;
        var deltaY = (current.Y - _dragStartScreen.Y) / dpi.DpiScaleY;
        var crossedDragThreshold =
            !_hasDragged && Math.Sqrt(deltaX * deltaX + deltaY * deltaY) > 4;
        _hasDragged |= crossedDragThreshold;
        if (crossedDragThreshold)
        {
            CancelScene();
        }
        Left = _dragStartLeft + deltaX;
        Top = _dragStartTop + deltaY;
    }

    private void PetMouseUp(object sender, MouseButtonEventArgs e)
    {
        if (!_dragging)
        {
            return;
        }
        _dragging = false;
        ReleaseMouseCapture();
        if (!_hasDragged)
        {
            HandleClick(_clickCount);
        }
        else
        {
            ClampToWorkArea();
            SetRole("run");
        }
    }

    private void HandleClick(int clickCount)
    {
        if (_activeScript == "boss")
        {
            _bossHits -= 1;
            Bounce(22);
            if (_bossHits <= 0)
            {
                Say("投降！你赢啦！", 1.5);
                ShowEffect("🎉");
                _sceneCancellation?.Cancel();
            }
            else
            {
                Say($"还差 {_bossHits} 下！", 1.0);
                ShowEffect($"BOSS × {_bossHits}");
            }
            return;
        }

        CancelScene();
        SetRole("pounce");
        Bounce(clickCount >= 2 ? 30 : 20);
        if (clickCount >= 2)
        {
            _horizontalSpeed = _horizontalSpeed < 0 ? -150 : 150;
            Say("呀！被发现了，快跑！", 1.3);
        }
        else
        {
            var phrase = _config.Phrases.Count > 0
                ? _config.Phrases[_random.Next(_config.Phrases.Count)]
                : "被你点到啦！";
            Say(phrase, 1.3);
        }
        var timer = new DispatcherTimer
        {
            Interval = TimeSpan.FromSeconds(2.2)
        };
        timer.Tick += (_, _) =>
        {
            timer.Stop();
            if (!_paused && _activeScript is null)
            {
                SetRole("run");
            }
        };
        timer.Start();
    }

    private void ScheduleMischief()
    {
        var range = _config.DefaultMischiefLevel switch
        {
            "gentle" => (22, 38),
            "wild" => (5, 10),
            _ => (10, 20)
        };
        _mischiefTimer.Interval = TimeSpan.FromSeconds(
            _random.Next(range.Item1, range.Item2 + 1)
        );
        _mischiefTimer.Start();
    }

    private void StartRandomMischief()
    {
        var choices = _config.EnabledScripts
            .Where(id => !string.IsNullOrWhiteSpace(id))
            .ToList();
        if (choices.Count > 0)
        {
            _ = RunMischiefAsync(choices[_random.Next(choices.Count)]);
        }
    }

    private async Task RunMischiefAsync(string script)
    {
        CancelScene();
        var cancellation = new CancellationTokenSource();
        _sceneCancellation = cancellation;
        _activeScript = script;
        var token = cancellation.Token;
        var workArea = SystemParameters.WorkArea;

        try
        {
            switch (script)
            {
                case "edgePeek":
                    SetRole("sneak");
                    Left = workArea.Left - Width * 0.55;
                    Top = workArea.Bottom - Height;
                    Say("嘘……别发现我", 2.0);
                    await Task.Delay(900, token);
                    Left = workArea.Left - Width * 0.25;
                    await Task.Delay(1800, token);
                    break;
                case "mouseHunt":
                    SetRole("sneak");
                    Say("别动……我看到鼠标了", 1.6);
                    var cursor = Forms.Cursor.Position;
                    Left = Math.Clamp(cursor.X - Width / 2, workArea.Left, workArea.Right - Width);
                    Top = Math.Clamp(cursor.Y - Height / 2, workArea.Top, workArea.Bottom - Height);
                    await Task.Delay(900, token);
                    SetRole("pounce");
                    Bounce(28);
                    Say("抓到你啦！", 1.2);
                    await Task.Delay(1500, token);
                    break;
                case "construction":
                    SetRole("idle");
                    ShowEffect("🚧 施工中");
                    Say("停一下，桌面施工中！", 2.0);
                    await Task.Delay(5000, token);
                    break;
                case "iconHeist":
                    SetRole("sneak");
                    ShowEffect("📁 借走啦");
                    Say("借一个图标玩一下！真的文件还在原位～", 2.6);
                    await Task.Delay(5000, token);
                    break;
                case "snackSpill":
                    SetRole("idle");
                    ShowEffect("🍪 ·  ·  ·");
                    Say("糟糕，零食撒了一地！", 2.0);
                    await Task.Delay(5000, token);
                    break;
                case "windowSit":
                    SetRole("idle");
                    ShowEffect("🪟");
                    Say("这里坐着刚刚好", 2.0);
                    await Task.Delay(4500, token);
                    break;
                case "windowHide":
                    SetRole("crawl");
                    Top = workArea.Top + workArea.Height * 0.35;
                    Say("来找我呀！", 2.0);
                    await Task.Delay(4500, token);
                    break;
                case "screenSmudge":
                    SetRole("idle");
                    ShowEffect("🖐️ 擦擦");
                    Say("我来擦屏幕……好像更花了", 2.4);
                    await Task.Delay(5000, token);
                    break;
                case "nap":
                    SetRole("sleep");
                    ShowEffect("Z z z");
                    Say("我就睡一下下……", 2.0);
                    await Task.Delay(6000, token);
                    break;
                case "boss":
                    _bossHits = 5;
                    SetRole("pounce");
                    ShowEffect("BOSS × 5");
                    Say("连续点我五次！", 2.0);
                    await Task.Delay(15000, token);
                    break;
            }
        }
        catch (TaskCanceledException)
        {
        }
        finally
        {
            if (ReferenceEquals(_sceneCancellation, cancellation))
            {
                _sceneCancellation.Dispose();
                _sceneCancellation = null;
                _activeScript = null;
                _bossHits = 0;
                HideEffect();
                ClampToWorkArea();
                if (!_paused)
                {
                    SetRole("run");
                }
            }
        }
    }

    private void CancelScene()
    {
        _sceneCancellation?.Cancel();
        _activeScript = null;
        _bossHits = 0;
        HideEffect();
    }

    private void ClampToWorkArea()
    {
        var workArea = SystemParameters.WorkArea;
        Left = Math.Clamp(Left, workArea.Left, workArea.Right - Width);
        Top = Math.Clamp(Top, workArea.Top, workArea.Bottom - Height);
    }

    private void BuildTrayMenu()
    {
        var menu = new Forms.ContextMenuStrip();
        menu.Items.Add(
            new Forms.ToolStripMenuItem(
                $"{_config.MenuIcon} {_config.DisplayName}"
            )
            {
                Enabled = false
            }
        );
        menu.Items.Add(new Forms.ToolStripSeparator());
        var call = new Forms.ToolStripMenuItem("叫它过来");
        call.Click += (_, _) => Dispatcher.Invoke(() =>
        {
            _paused = false;
            CancelScene();
            var workArea = SystemParameters.WorkArea;
            Left = workArea.Right - Width - 30;
            Top = workArea.Bottom - Height;
            SetRole("idle");
            Say("我来啦！", 1.8);
            Bounce(20);
        });
        menu.Items.Add(call);

        var actionMenu = new Forms.ToolStripMenuItem("播放动作");
        foreach (var action in _config.Actions.Where(item => item.ShowInMenu))
        {
            var item = new Forms.ToolStripMenuItem(action.Title);
            item.Click += (_, _) => Dispatcher.Invoke(() =>
            {
                CancelScene();
                SetAction(action.Id);
                Say($"正在播放：{action.Title}", 1.8);
            });
            actionMenu.DropDownItems.Add(item);
        }
        menu.Items.Add(actionMenu);

        var scriptMenu = new Forms.ToolStripMenuItem("立即捣乱");
        foreach (var script in _config.EnabledScripts)
        {
            var item = new Forms.ToolStripMenuItem(ScriptTitle(script));
            item.Click += (_, _) => Dispatcher.Invoke(() => _ = RunMischiefAsync(script));
            scriptMenu.DropDownItems.Add(item);
        }
        menu.Items.Add(scriptMenu);

        var pause = new Forms.ToolStripMenuItem("暂停");
        pause.Click += (_, _) => Dispatcher.Invoke(() =>
        {
            _paused = !_paused;
            pause.Text = _paused ? "继续" : "暂停";
            CancelScene();
            if (_paused)
            {
                SetRole("sleep");
                ShowEffect("Z z z");
                Say("先歇一会儿～", 1.8);
            }
            else
            {
                HideEffect();
                SetRole("run");
                Say("我又来啦！", 1.4);
            }
        });
        menu.Items.Add(pause);
        menu.Items.Add(new Forms.ToolStripSeparator());

        var exit = new Forms.ToolStripMenuItem($"退出{_config.DisplayName}");
        exit.Click += (_, _) => Dispatcher.Invoke(() =>
        {
            _trayIcon.Visible = false;
            System.Windows.Application.Current.Shutdown();
        });
        menu.Items.Add(exit);

        _trayIcon.Icon = System.Drawing.SystemIcons.Application;
        _trayIcon.Text = _config.DisplayName[..Math.Min(_config.DisplayName.Length, 63)];
        _trayIcon.ContextMenuStrip = menu;
        _trayIcon.Visible = true;
        _trayIcon.DoubleClick += (_, _) => Dispatcher.Invoke(() =>
        {
            Show();
            Activate();
        });
    }

    private static string ScriptTitle(string id) => id switch
    {
        "edgePeek" => "屏幕边缘探头",
        "mouseHunt" => "追鼠标",
        "construction" => "桌面施工",
        "iconHeist" => "偷图标替身",
        "snackSpill" => "撒零食",
        "windowSit" => "坐窗口",
        "windowHide" => "捉迷藏",
        "screenSmudge" => "擦花屏幕",
        "nap" => "装睡",
        "boss" => "Boss 战",
        _ => id
    };
}
