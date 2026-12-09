using System.Security.Claims;
using ApprovalFlow.BLL;
using Microsoft.AspNetCore.Mvc;
namespace ApprovalFlow.API.Controllers;
[ApiController]
public abstract class ApiControllerBase:ControllerBase
{
    protected string Actor=>User.FindFirstValue("sub")??throw new AuthenticationException();
    protected static Guid Key(string? value)
    {if(!Guid.TryParseExact(value,"D",out var key)||key==Guid.Empty)throw new InputException("A non-empty UUID Idempotency-Key is required.");return key;}
}
