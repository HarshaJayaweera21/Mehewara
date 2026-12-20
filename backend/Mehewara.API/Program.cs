using System.Text;
using System.Text.Json;
using Mehewara.API.Common;
using Mehewara.API.Data;
using Mehewara.API.Integrations.AiService;
using Mehewara.API.Integrations.Cloudinary;
using Mehewara.API.Middleware;
using Mehewara.API.Services.Implementations;
using Mehewara.API.Services.Interfaces;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using Microsoft.OpenApi.Models;

var builder = WebApplication.CreateBuilder(args);

// 1. Database
builder.Services.AddDbContext<AppDbContext>(options =>
    options.UseNpgsql(builder.Configuration.GetConnectionString("DefaultConnection")));

// 2. JWT Configuration & Authentication
builder.Services.Configure<JwtSettings>(builder.Configuration.GetSection("Jwt"));
var jwtKey = builder.Configuration["Jwt:Key"] ?? "MehewaraSecretKeyForJwtAuthentication2026!MustBeVeryLongAndSecure";
var jwtIssuer = builder.Configuration["Jwt:Issuer"] ?? "MehewaraAPI";
var jwtAudience = builder.Configuration["Jwt:Audience"] ?? "MehewaraClient";

builder.Services.AddAuthentication(options =>
{
    options.DefaultAuthenticateScheme = JwtBearerDefaults.AuthenticationScheme;
    options.DefaultChallengeScheme = JwtBearerDefaults.AuthenticationScheme;
})
.AddJwtBearer(options =>
{
    options.RequireHttpsMetadata = false;
    options.SaveToken = true;
    options.TokenValidationParameters = new TokenValidationParameters
    {
        ValidateIssuerSigningKey = true,
        IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwtKey)),
        ValidateIssuer = true,
        ValidIssuer = jwtIssuer,
        ValidateAudience = true,
        ValidAudience = jwtAudience,
        ValidateLifetime = true,
        ClockSkew = TimeSpan.Zero
    };
});

builder.Services.AddAuthorization();

// 3. Application Services
builder.Services.Configure<CloudinarySettings>(builder.Configuration.GetSection("Cloudinary"));
builder.Services.AddScoped<IPhotoStorageService, CloudinaryPhotoStorageService>();
builder.Services.AddScoped<ITokenService, TokenService>();
builder.Services.AddScoped<IAuthService, AuthService>();
builder.Services.AddScoped<IProblemService, ProblemService>();
builder.Services.AddScoped<IProblemConsolidationService, ProblemConsolidationService>();
builder.Services.AddMemoryCache();
builder.Services.AddSingleton<ICrewLocationService, CrewLocationService>();
builder.Services.AddScoped<ICrewService, CrewService>();
builder.Services.AddScoped<IDispatchService, DispatchService>();
builder.Services.AddScoped<IWorkOrderService, WorkOrderService>();
builder.Services.AddScoped<IReportService, ReportService>();
builder.Services.AddScoped<AiReviewService>();
builder.Services.AddHostedService<AiReviewWorker>();
builder.Services.AddHttpClient("AiReview", client => client.Timeout = TimeSpan.FromSeconds(150));
builder.Services.AddHttpClient<IAiWorkflowClient, AiWorkflowClient>(client => client.Timeout = TimeSpan.FromMinutes(5));

// 4. Controllers & Standardized Validation Error Formatting
builder.Services.AddControllers()
    .ConfigureApiBehaviorOptions(options =>
    {
        options.InvalidModelStateResponseFactory = context =>
        {
            var errors = context.ModelState
                .Where(e => e.Value?.Errors.Count > 0)
                .ToDictionary(
                    kvp => JsonNamingPolicy.CamelCase.ConvertName(kvp.Key),
                    kvp => kvp.Value!.Errors.Select(e => e.ErrorMessage).ToArray()
                );

            var errorResponse = new
            {
                error = new
                {
                    code = "VALIDATION_ERROR",
                    message = "One or more fields are invalid.",
                    details = errors,
                    traceId = context.HttpContext.TraceIdentifier
                }
            };

            return new BadRequestObjectResult(errorResponse);
        };
    });

// 5. CORS
var configuredCorsOrigins = builder.Configuration
    .GetSection("Cors:AllowedOrigins")
    .Get<string[]>() ?? Array.Empty<string>();

builder.Services.AddCors(options =>
{
    options.AddPolicy("AllowFrontend", policy =>
    {
        policy.WithOrigins(configuredCorsOrigins)
              .AllowAnyHeader()
              .AllowAnyMethod()
              .AllowCredentials();
    });
});

// 6. Swagger / OpenAPI with Bearer Authorization
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen(c =>
{
    c.SwaggerDoc("v1", new OpenApiInfo
    {
        Title = "Mehewara API",
        Version = "v1",
        Description = "Authoritative REST API for Mehewara Municipal Works Management and Dispatch System"
    });

    c.AddSecurityDefinition("Bearer", new OpenApiSecurityScheme
    {
        Description = "JWT Authorization header using the Bearer scheme. Enter your JWT token below.",
        Name = "Authorization",
        In = ParameterLocation.Header,
        Type = SecuritySchemeType.Http,
        Scheme = "bearer",
        BearerFormat = "JWT"
    });

    c.AddSecurityRequirement(new OpenApiSecurityRequirement
    {
        {
            new OpenApiSecurityScheme
            {
                Reference = new OpenApiReference
                {
                    Type = ReferenceType.SecurityScheme,
                    Id = "Bearer"
                }
            },
            Array.Empty<string>()
        }
    });
});

var app = builder.Build();

// 7. Global Exception Handling Middleware (First in HTTP pipeline)
app.UseMiddleware<GlobalExceptionHandlingMiddleware>();

// 8. Swagger can be enabled for evaluator access through Swagger:Enabled=true.
if (app.Configuration.GetValue<bool>("Swagger:Enabled"))
{
    app.UseSwagger();
    app.UseSwaggerUI(c =>
    {
        c.SwaggerEndpoint("/swagger/v1/swagger.json", "Mehewara API v1");
    });
}

app.UseCors("AllowFrontend");

var uploadsDir = Path.Combine(app.Environment.ContentRootPath, "uploads");
if (!Directory.Exists(uploadsDir))
{
    Directory.CreateDirectory(uploadsDir);
}
var profilesUploadDir = Path.Combine(uploadsDir, "profiles");
if (!Directory.Exists(profilesUploadDir))
{
    Directory.CreateDirectory(profilesUploadDir);
}

app.UseStaticFiles(new StaticFileOptions
{
    FileProvider = new Microsoft.Extensions.FileProviders.PhysicalFileProvider(uploadsDir),
    RequestPath = "/uploads"
});

if (app.Configuration.GetValue<bool>("Https:Enabled"))
{
    app.UseHttpsRedirection();
}

app.UseAuthentication();
app.UseAuthorization();

app.MapControllers();

app.MapGet("/health", () => Results.Ok(new
{
    status = "healthy",
    service = "mehewara-api"
}));

// 9. Database migrations and seeding
using (var scope = app.Services.CreateScope())
{
    var services = scope.ServiceProvider;
    var logger = services.GetRequiredService<ILogger<Program>>();
    try
    {
        var dbContext = services.GetRequiredService<AppDbContext>();
        // Deploy EF migrations explicitly before startup; never create an unversioned schema here.
        // Several API instances can start at once (ECS runs 2); the lock makes them seed one at a time.
        await dbContext.Database.OpenConnectionAsync();
        await dbContext.Database.ExecuteSqlRawAsync("SELECT pg_advisory_lock(727001)");
        try { await DbSeeder.SeedAsync(dbContext, logger); }
        finally { await dbContext.Database.ExecuteSqlRawAsync("SELECT pg_advisory_unlock(727001)"); }
    }
    catch (Exception ex)
    {
        logger.LogError(ex, "Failed to connect to database or execute seeder.");
    }
}

app.Run();
