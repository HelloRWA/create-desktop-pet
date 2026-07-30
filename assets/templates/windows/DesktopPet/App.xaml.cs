using System.Windows;

namespace DesktopPet;

public partial class App : System.Windows.Application
{
    private MainWindow? _window;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        var config = PetConfig.Load();
        _window = new MainWindow(config);
        _window.Show();
    }
}
