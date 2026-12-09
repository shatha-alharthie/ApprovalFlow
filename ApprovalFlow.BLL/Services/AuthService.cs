using System.Security.Cryptography;
using System.Text;
using ApprovalFlow.DAL.Repositories;
namespace ApprovalFlow.BLL.Services;
public sealed record AccessGrant(string Token,DateTime ExpiresAt);
public interface IAccessTokenIssuer {AccessGrant Issue(string publicID,string role);}
public sealed record SessionResponse(string AccessToken,DateTime AccessTokenExpiresAt,string RefreshToken,DateTime RefreshTokenExpiresAt,string PublicID,string Role);
public sealed class AuthService(IAuthRepository auth,IUsersRepository users,IAccessTokenIssuer issuer)
{
    // Unknown users still pay the BCrypt verification cost. No usable account secret is embedded.
    private static readonly string DummyHash=BCrypt.Net.BCrypt.HashPassword(Convert.ToBase64String(RandomNumberGenerator.GetBytes(32)),12);
    public static string GeneratePasswordHash(string password){Validation.Password(password);return BCrypt.Net.BCrypt.HashPassword(password,12);}
    private static string NewToken()=>Convert.ToBase64String(RandomNumberGenerator.GetBytes(32));
    private static byte[] Hash(string token)=>SHA256.HashData(Encoding.UTF8.GetBytes(token));
    private static DateTime Expiry()=>DateTime.UtcNow.AddDays(7).AddSeconds(-10);
    private static void CheckToken(string? token)
    {if(token is null||token.Length!=44)throw new AuthenticationException(); Span<byte> bytes=stackalloc byte[32]; if(!Convert.TryFromBase64String(token,bytes,out int count)||count!=32||Convert.ToBase64String(bytes)!=token)throw new AuthenticationException();}
    public async Task<SessionResponse> LoginAsync(string username,string password,CancellationToken ct)
    {
        Validation.Text(username,100,"Username"); Validation.Password(password);
        var user=await auth.GetByUsernameAsync(username,ct);
        bool valid=BCrypt.Net.BCrypt.Verify(password,user?.PasswordHash??DummyHash);
        if(user is null||!valid||!user.IsActive)throw new AuthenticationException();
        var token=NewToken();var expiry=Expiry();
        await auth.CreateAsync(user.PublicID,Hash(token),Guid.NewGuid(),expiry,ct);
        var current=await users.GetByPublicIDAsync(user.PublicID,user.PublicID,ct);
        if(current is null||!current.IsActive)throw new AuthenticationException();
        return Session(current.PublicID,current.Role,token,expiry);
    }
    public async Task<SessionResponse> RefreshAsync(string refreshToken,CancellationToken ct)
    {
        CheckToken(refreshToken);var token=NewToken();var expiry=Expiry();
        var rotated=await auth.RotateAsync(Hash(refreshToken),Hash(token),expiry,ct);
        if(rotated.Outcome!="Rotated"||rotated.PublicID is null||rotated.Role is null)throw new AuthenticationException();
        return Session(rotated.PublicID,rotated.Role,token,expiry);
    }
    public Task LogoutAsync(string actor,string refreshToken,CancellationToken ct){Validation.Id(actor,9,"ActorPublicID");CheckToken(refreshToken);return auth.RevokeAsync(actor,Hash(refreshToken),ct);}
    public Task LogoutAllAsync(string actor,CancellationToken ct){Validation.Id(actor,9,"ActorPublicID");return auth.RevokeAllAsync(actor,ct);}
    private SessionResponse Session(string id,string role,string refresh,DateTime expiry)
    {var access=issuer.Issue(id,role);return new(access.Token,access.ExpiresAt,refresh,expiry,id,role);}
}
