cmake_minimum_required(VERSION 3.20)
project(proctool VERSION 0.2.0 LANGUAGES C)

add_executable(${PROJECT_NAME} src/proctool.c)
target_compile_options(proctool PRIVATE -Wall -Wextra)
target_link_options(proctool PRIVATE -static)