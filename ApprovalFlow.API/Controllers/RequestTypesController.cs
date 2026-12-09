using ApprovalFlow.API.Contracts;
using ApprovalFlow.BLL.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
namespace ApprovalFlow.API.Controllers;
[Authorize]
public sealed class RequestTypesController(RequestTypesService service):ApiControllerBase
{
    [HttpPost("/api/request-types")]
    [Authorize(Roles="Admin")]
    public async Task<IActionResult> Create([FromHeader(Name="Idempotency-Key")] string? idempotencyKey, [FromBody] RequestTypesCreateBody body, CancellationToken ct)
    {
        var result=await service.CreateAsync(Actor, body.Code, body.Name, Key(idempotencyKey), ct);
        return StatusCode(result.Replayed?200:201,result);
    }
    [HttpPut("/api/request-types/{typePublicID}")]
    [Authorize(Roles="Admin")]
    public async Task<IActionResult> Update([FromRoute] string typePublicID, [FromHeader(Name="Idempotency-Key")] string? idempotencyKey, [FromBody] RequestTypesUpdateBody body, CancellationToken ct)
    {
        var result=await service.UpdateAsync(Actor, typePublicID, body.Name, Key(idempotencyKey), ct);
        return Ok(result);
    }
    [HttpPatch("/api/request-types/{typePublicID}/active")]
    [Authorize(Roles="Admin")]
    public async Task<IActionResult> SetActive([FromRoute] string typePublicID, [FromHeader(Name="Idempotency-Key")] string? idempotencyKey, [FromBody] RequestTypesSetActiveBody body, CancellationToken ct)
    {
        var result=await service.SetActiveAsync(Actor, typePublicID, body.IsActive ?? throw new ApprovalFlow.BLL.InputException("IsActive is required."), Key(idempotencyKey), ct);
        return Ok(result);
    }
    [HttpGet("/api/request-types")]
    public async Task<IActionResult> List(CancellationToken ct, [FromQuery] int offset=0, [FromQuery] int pageSize=50)
    {
        var result=await service.ListAsync(Actor, offset, pageSize, ct);
        return Ok(result);
    }
}
