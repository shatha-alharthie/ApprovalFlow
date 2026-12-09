using System.Text;
namespace ApprovalFlow.BLL;
public sealed class InputException(string message):Exception(message) {}
public sealed class AuthenticationException():Exception("Invalid credentials or session.") {}
public static class Validation
{
    public static void Text(string? s,int max,string field,bool required=true)
    {if(s is null ? required : (required && string.IsNullOrWhiteSpace(s)) || s.Length>max)throw new InputException($"Invalid {field}; maximum {max} characters.");}
    public static void Id(string? s,int size,string field)
    {if(s is null||s.Length!=size||s[0]=='0'||s.Any(c=>c<'0'||c>'9'))throw new InputException($"Invalid {field}; expected {size} digits.");}
    public static void Positive(int value,string field){if(value<1)throw new InputException($"Invalid {field}.");}
    public static void Pagination(int offset,int pageSize){if(offset<0||pageSize is <1 or >100)throw new InputException("Invalid pagination.");}
    public static void OperationKey(Guid key){if(key==Guid.Empty)throw new InputException("A non-empty UUID Idempotency-Key is required.");}
    public static void Role(string? role){if(role is not ("Admin" or "Requester" or "Approver" or "Auditor"))throw new InputException("Invalid role.");}
    public static void Password(string? password){if(password is null||password.Length<12||Encoding.UTF8.GetByteCount(password)>72||password.Contains('\0'))throw new InputException("Password must have at least 12 characters and at most 72 UTF-8 bytes.");}
    public static void Code(string? code){Text(code,30,"Code");if(code!.Any(c=>c>127||char.IsControl(c)))throw new InputException("Code must contain ASCII text.");}
}
