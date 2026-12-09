using ApprovalFlow.API.Contracts;
using ApprovalFlow.BLL.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
namespace ApprovalFlow.API.Controllers;
[Authorize]
public sealed class RequestsController(RequestsService service):ApiControllerBase
{
    [HttpPost("/api/requests")]
    [Authorize(Roles="Requester")]
    public async Task<IActionResult> Create([FromHeader(Name="Idempotency-Key")] string? idempotencyKey, [FromBody] RequestsCreateBody body, CancellationToken ct)
    {
        var result=await service.CreateAsync(Actor, body.TypePublicID, body.Title, body.Description, Key(idempotencyKey), ct);
        return StatusCode(result.Replayed?200:201,result);
    }
    [HttpPut("/api/requests/{requestPublicID}")]
    [Authorize(Roles="Requester")]
    public async Task<IActionResult> UpdateDraft([FromRoute] string requestPublicID, [FromHeader(Name="Idempotency-Key")] string? idempotencyKey, [FromBody] RequestsUpdateDraftBody body, CancellationToken ct)
    {
        var result=await service.UpdateDraftAsync(Actor, requestPublicID, body.Title, body.Description, Key(idempotencyKey), ct);
        return Ok(result);
    }
    [HttpPost("/api/requests/{requestPublicID}/submit")]
    [Authorize(Roles="Requester")]
    public async Task<IActionResult> Submit([FromRoute] string requestPublicID, [FromHeader(Name="Idempotency-Key")] string? idempotencyKey, CancellationToken ct)
    {
        var result=await service.SubmitAsync(Actor, requestPublicID, Key(idempotencyKey), ct);
        return Ok(result);
    }
    [HttpPost("/api/requests/{requestPublicID}/cancel")]
    [Authorize(Roles="Requester")]
    public async Task<IActionResult> Cancel([FromRoute] string requestPublicID, [FromHeader(Name="Idempotency-Key")] string? idempotencyKey, CancellationToken ct)
    {
        var result=await service.CancelAsync(Actor, requestPublicID, Key(idempotencyKey), ct);
        return Ok(result);
    }
    [HttpGet("/api/requests/{requestPublicID}")]
    public async Task<IActionResult> GetDetails([FromRoute] string requestPublicID, CancellationToken ct)
    {
        var result=await service.GetDetailsAsync(Actor, requestPublicID, ct);
        return Ok(result);
    }
    [HttpGet("/api/requests/mine")]
    [Authorize(Roles="Requester")]
    public async Task<IActionResult> ListMine(CancellationToken ct, [FromQuery] int offset=0, [FromQuery] int pageSize=50)
    {
        var result=await service.ListMineAsync(Actor, offset, pageSize, ct);
        return Ok(result);
    }
    [HttpGet("/api/requests/assigned")]
    [Authorize(Roles="Approver")]
    public async Task<IActionResult> ListAssigned(CancellationToken ct, [FromQuery] int offset=0, [FromQuery] int pageSize=50)
    {
        var result=await service.ListAssignedAsync(Actor, offset, pageSize, ct);
        return Ok(result);
    }
    [HttpGet("/api/requests/audit")]
    [Authorize(Roles="Auditor")]
    public async Task<IActionResult> ListForAudit(CancellationToken ct, [FromQuery] int offset=0, [FromQuery] int pageSize=50)
    {
        var result=await service.ListForAuditAsync(Actor, offset, pageSize, ct);
        return Ok(result);
    }
}
