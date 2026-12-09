using ApprovalFlow.API.Contracts;
using ApprovalFlow.BLL.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
namespace ApprovalFlow.API.Controllers;
[Route("api/auth")]
[Authorize]
public sealed class AuthController(AuthService service,UsersService users):ApiControllerBase
{
    [AllowAnonymous,HttpPost("login"),EnableRateLimiting("auth")]
    public async Task<IActionResult> Login(LoginBody body,CancellationToken ct)
    {Response.Headers.CacheControl="no-store";return Ok(await service.LoginAsync(body.Username,body.Password,ct));}
    [AllowAnonymous,HttpPost("refresh"),EnableRateLimiting("auth")]
    public async Task<IActionResult> Refresh(RefreshBody body,CancellationToken ct)
    {Response.Headers.CacheControl="no-store";return Ok(await service.RefreshAsync(body.RefreshToken,ct));}
    [HttpPost("logout")]
    public async Task<IActionResult> Logout(RefreshBody body,CancellationToken ct){await service.LogoutAsync(Actor,body.RefreshToken,ct);return NoContent();}
    [HttpPost("logout-all")]
    public async Task<IActionResult> LogoutAll(CancellationToken ct){await service.LogoutAllAsync(Actor,ct);return NoContent();}
    [HttpGet("me")]
    public async Task<IActionResult> Me(CancellationToken ct){var user=await users.GetByPublicIDAsync(Actor,Actor,ct);return user is null?Problem(statusCode:404,title:"Resource not found."):Ok(user);}
}
