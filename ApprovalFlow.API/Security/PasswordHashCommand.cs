using ApprovalFlow.BLL;
using System.Text;
namespace ApprovalFlow.API.Security;
internal static class PasswordHashCommand
{
    public static int Run()
    {
        if(Console.IsInputRedirected){Console.Error.WriteLine("Use an interactive terminal.");return 2;}
        try
        {
            Console.Error.Write("Password (hidden): ");var password=Read();Console.Error.WriteLine();
            Validation.Password(password);Console.WriteLine(ApprovalFlow.BLL.Services.AuthService.GeneratePasswordHash(password));return 0;
        }
        catch(InputException e){Console.Error.WriteLine(e.Message);return 2;}
    }
    private static string Read()
    {
        var buffer=new StringBuilder();
        while(true){var k=Console.ReadKey(true);if(k.Key==ConsoleKey.Enter)return buffer.ToString();if(k.Key==ConsoleKey.Backspace){if(buffer.Length>0)buffer.Length--;}else if(!char.IsControl(k.KeyChar))buffer.Append(k.KeyChar);}
    }
}
