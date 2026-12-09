using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using Microsoft.IdentityModel.Tokens;
using ApprovalFlow.BLL.Services;
namespace ApprovalFlow.API.Security;
public sealed class JwtTokenIssuer(JwtSettings settings):IAccessTokenIssuer
{
    public AccessGrant Issue(string publicID,string role)
    {
        var now=DateTime.UtcNow;var expiry=now.AddMinutes(10);
        var claims=new[]{new Claim(JwtRegisteredClaimNames.Sub,publicID),new Claim("role",role),new Claim(JwtRegisteredClaimNames.Jti,Guid.NewGuid().ToString("D"))};
        var token=new JwtSecurityToken(settings.Issuer,settings.Audience,claims,now,expiry,new SigningCredentials(new SymmetricSecurityKey(settings.GetKey()),SecurityAlgorithms.HmacSha256));
        return new(new JwtSecurityTokenHandler().WriteToken(token),expiry);
    }
}
