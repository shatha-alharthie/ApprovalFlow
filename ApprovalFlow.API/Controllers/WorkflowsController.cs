using ApprovalFlow.API.Contracts;
using ApprovalFlow.BLL.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
namespace ApprovalFlow.API.Controllers;
[Authorize]
public sealed class WorkflowsController(WorkflowsService service):ApiControllerBase
{
    [HttpPost("/api/request-types/{typePublicID}/workflows")]
    [Authorize(Roles="Admin")]
    public async Task<IActionResult> CreateVersion([FromRoute] string typePublicID, [FromHeader(Name="Idempotency-Key")] string? idempotencyKey, [FromBody] WorkflowsCreateVersionBody body, CancellationToken ct)
    {
        var result=await service.CreateVersionAsync(Actor, typePublicID, body.Name, Key(idempotencyKey), ct);
        return StatusCode(result.Replayed?200:201,result);
    }
    [HttpPost("/api/workflows/{workflowPublicID}/publish")]
    [Authorize(Roles="Admin")]
    public async Task<IActionResult> Publish([FromRoute] string workflowPublicID, [FromHeader(Name="Idempotency-Key")] string? idempotencyKey, CancellationToken ct)
    {
        var result=await service.PublishAsync(Actor, workflowPublicID, Key(idempotencyKey), ct);
        return Ok(result);
    }
    [HttpPost("/api/workflows/{workflowPublicID}/deactivate")]
    [Authorize(Roles="Admin")]
    public async Task<IActionResult> Deactivate([FromRoute] string workflowPublicID, [FromHeader(Name="Idempotency-Key")] string? idempotencyKey, CancellationToken ct)
    {
        var result=await service.DeactivateAsync(Actor, workflowPublicID, Key(idempotencyKey), ct);
        return Ok(result);
    }
    [HttpGet("/api/request-types/{typePublicID}/workflows")]
    [Authorize(Roles="Admin")]
    public async Task<IActionResult> ListVersions([FromRoute] string typePublicID, CancellationToken ct, [FromQuery] int offset=0, [FromQuery] int pageSize=50)
    {
        var result=await service.ListVersionsAsync(Actor, typePublicID, offset, pageSize, ct);
        return Ok(result);
    }
    [HttpGet("/api/workflows/{workflowPublicID}")]
    [Authorize(Roles="Admin")]
    public async Task<IActionResult> GetDetails([FromRoute] string workflowPublicID, CancellationToken ct)
    {
        var result=await service.GetDetailsAsync(Actor, workflowPublicID, ct);
        if(result is null)return Problem(statusCode:404,title:"Resource not found.");
        return Ok(result);
    }
}
