output "api_gateway_public_ip" {
  value = aws_instance.api_gateway.public_ip
}

output "engine_private_ip" {
  value = aws_instance.engine.private_ip
}

output "inference_private_ip" {
  value = aws_instance.inference.private_ip
}

output "caller_private_ip" {
  value = aws_instance.caller.private_ip
}
