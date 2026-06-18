# Stage 1: Build Angular frontend
FROM node:20-alpine AS angular-build
WORKDIR /app
COPY src/OMFG.Web/package.json src/OMFG.Web/package-lock.json ./
RUN npm ci
COPY src/OMFG.Web/ .
RUN npm run build --prod

# Stage 2: Build .NET API
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS dotnet-build
WORKDIR /src
COPY . .
RUN dotnet publish src/OMFG.Api/OMFG.Api.csproj -c Release -o /app/publish

# Stage 3: Runtime
FROM mcr.microsoft.com/dotnet/aspnet:10.0 AS runtime
WORKDIR /app

# Create non-root user
RUN adduser --disabled-password --gecos '' appuser

# Copy published .NET app
COPY --from=dotnet-build /app/publish .

# Copy Angular build output to wwwroot
COPY --from=angular-build /app/dist/omfg-web/browser ./wwwroot

# Switch to non-root user
USER appuser

EXPOSE 8080

ENV ASPNETCORE_URLS=http://+:8080
ENV ASPNETCORE_ENVIRONMENT=Production

ENTRYPOINT ["dotnet", "OMFG.Api.dll"]
