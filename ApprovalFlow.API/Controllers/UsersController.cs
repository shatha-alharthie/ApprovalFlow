using ApprovalFlow.API.Contracts;
using ApprovalFlow.BLL.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
namespace ApprovalFlow.API.Controllers;
[Authorize]
public sealed class UsersController(UsersService service):ApiControllerBase
{
    [HttpPost("/api/users")]
    [Authorize(Roles="Admin")]
    public async Task<IActionResult> Create([FromBody] UsersCreateBody body, CancellationToken ct)
    {
        var result=await service.CreateAsync(Actor, body.FullName, body.Username, body.Password, body.Role, ct);
        return StatusCode(result.Replayed?200:201,result);
    }
    [HttpPut("/api/users/{userPublicID}")]
    [Authorize(Roles="Admin")]
    public async Task<IActionResult> Update([FromRoute] string userPublicID, [FromBody] UsersUpdateBody body, CancellationToken ct)
    {
        var result=await service.UpdateAsync(Actor, userPublicID, body.FullName, body.Username, ct);
        return Ok(result);
    }
    [HttpPatch("/api/users/{userPublicID}/active")]
    [Authorize(Roles="Admin")]
    public async Task<IActionResult> SetActive([FromRoute] string userPublicID, [FromBody] UsersSetActiveBody body, CancellationToken ct)
    {
        var result=await service.SetActiveAsync(Actor, userPublicID, body.IsActive ?? throw new ApprovalFlow.BLL.InputException("IsActive is required."), ct);
        return Ok(result);
    }
    [HttpPatch("/api/users/{userPublicID}/role")]
    [Authorize(Roles="Admin")]
    public async Task<IActionResult> ChangeRole([FromRoute] string userPublicID, [FromBody] UsersChangeRoleBody body, CancellationToken ct)
    {
        var result=await service.ChangeRoleAsync(Actor, userPublicID, body.Role, ct);
        return Ok(result);
    }
    [HttpGet("/api/users/{userPublicID}")]
    public async Task<IActionResult> GetByPublicID([FromRoute] string userPublicID, CancellationToken ct)
    {
        var result=await service.GetByPublicIDAsync(Actor, userPublicID, ct);
        if(result is null)return Problem(statusCode:404,title:"Resource not found.");
        return Ok(result);
    }
    [HttpGet("/api/users")]
    [Authorize(Roles="Admin")]
    public async Task<IActionResult> List(CancellationToken ct, [FromQuery] int offset=0, [FromQuery] int pageSize=50)
    {
        var result=await service.ListAsync(Actor, offset, pageSize, ct);
        return Ok(result);
    }
}
