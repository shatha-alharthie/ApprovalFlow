using ApprovalFlow.API.Contracts;
using ApprovalFlow.BLL.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
namespace ApprovalFlow.API.Controllers;
[Authorize]
public sealed class WorkflowStepsController(WorkflowStepsService service):ApiControllerBase
{
    [HttpPost("/api/workflows/{workflowPublicID}/steps")]
    [Authorize(Roles="Admin")]
    public async Task<IActionResult> Add([FromRoute] string workflowPublicID, [FromHeader(Name="Idempotency-Key")] string? idempotencyKey, [FromBody] WorkflowStepsAddBody body, CancellationToken ct)
    {
        var result=await service.AddAsync(Actor, workflowPublicID, body.StepOrder, body.Name, body.ApproverPublicID, Key(idempotencyKey), ct);
        return StatusCode(result.Replayed?200:201,result);
    }
    [HttpPut("/api/workflows/{workflowPublicID}/steps/{stepOrder}")]
    [Authorize(Roles="Admin")]
    public async Task<IActionResult> Update([FromRoute] string workflowPublicID, [FromRoute] int stepOrder, [FromHeader(Name="Idempotency-Key")] string? idempotencyKey, [FromBody] WorkflowStepsUpdateBody body, CancellationToken ct)
    {
        var result=await service.UpdateAsync(Actor, workflowPublicID, stepOrder, body.Name, body.ApproverPublicID, Key(idempotencyKey), ct);
        return Ok(result);
    }
    [HttpDelete("/api/workflows/{workflowPublicID}/steps/{stepOrder}")]
    [Authorize(Roles="Admin")]
    public async Task<IActionResult> Remove([FromRoute] string workflowPublicID, [FromRoute] int stepOrder, [FromHeader(Name="Idempotency-Key")] string? idempotencyKey, CancellationToken ct)
    {
        var result=await service.RemoveAsync(Actor, workflowPublicID, stepOrder, Key(idempotencyKey), ct);
        return Ok(result);
    }
}
