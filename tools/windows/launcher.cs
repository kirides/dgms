// "Digital World.exe": starts digital-world.love with the love.exe beside it. Joining the two files into one program would be simpler, but
// LÖVE then keeps its saves in another folder than a checkout and the plain .love file do.
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;

[assembly: AssemblyTitle("Digital World")]
[assembly: AssemblyProduct("Digital World")]

static class Launcher
{
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern int MessageBoxW(IntPtr owner, string text, string title, uint type);

    static int Main(string[] args)
    {
        string here = AppDomain.CurrentDomain.BaseDirectory;
        string love = Path.Combine(here, "love.exe"), game = Path.Combine(here, "digital-world.love");
        if (!File.Exists(love) || !File.Exists(game))
        {
            MessageBoxW(IntPtr.Zero, "love.exe or digital-world.love is missing. Please unpack the whole zip first.", "Digital World", 0x10);
            return 1;
        }
        string line = "\"" + game + "\"";
        foreach (string a in args) line += " \"" + a + "\"";
        Process.Start(new ProcessStartInfo(love, line) { UseShellExecute = false, WorkingDirectory = here });
        return 0;
    }
}
