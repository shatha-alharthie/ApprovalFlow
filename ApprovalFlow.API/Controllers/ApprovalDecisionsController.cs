using ApprovalFlow.API.Contracts;
using ApprovalFlow.BLL.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
namespace ApprovalFlow.API.Controllers;
[Authorize]
public sealed class ApprovalDecisionsController(ApprovalDecisionsService service):ApiControllerBase
{
    [HttpPost("/api/requests/{requestPublicID}/approve")]
    [Authorize(Roles="Approver")]
    public async Task<IActionResult> Approve([FromRoute] string requestPublicID, [FromHeader(Name="Idempotency-Key")] string? idempotencyKey, [FromBody] ApprovalDecisionsApproveBody body, CancellationToken ct)
    {
        var result=await service.ApproveAsync(Actor, requestPublicID, body.ExpectedStepOrder, body.Comment, Key(idempotencyKey), ct);
        return Ok(result);
    }
    [HttpPost("/api/requests/{requestPublicID}/reject")]
    [Authorize(Roles="Approver")]
    public async Task<IActionResult> Reject([FromRoute] string requestPublicID, [FromHeader(Name="Idempotency-Key")] string? idempotencyKey, [FromBody] ApprovalDecisionsRejectBody body, CancellationToken ct)
    {
        var result=await service.RejectAsync(Actor, requestPublicID, body.ExpectedStepOrder, body.Comment, Key(idempotencyKey), ct);
        return Ok(result);
    }
    [HttpGet("/api/requests/{requestPublicID}/decisions")]
    public async Task<IActionResult> GetHistory([FromRoute] string requestPublicID, CancellationToken ct)
    {
        var result=await service.GetHistoryAsync(Actor, requestPublicID, ct);
        return Ok(result);
    }
}
