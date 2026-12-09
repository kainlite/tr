%{
  title: "What exactly is a container?",
  author: "Gabriel Garrido",
  description: "This will be a short course to master docker on linux, check the high level overview to learn more and
  be the first to sponsor this content",
  tags: ~w(docker docker-course),
  published: false,
  image: "docker-logo.svg",
  sponsored: true,
  video: "AQpBRVMuR0NNLlYxr3Oe7hVldg5uA8JYE8xaibEkXvpftYwwajjIk05yhtnMmXmLZWzDhME7f9Au3E/QTZm5v3h90mI2lSIGKSJhIHc=",
  encrypted_content: true,
  lang: "en"
}
---

### Introduction and agenda

This course will help you understand and demistify docker, so you will have the confidence necessary to use it and
deploy it in any project. Having a strong foundation will help you understand and manage containers at any scale.

#### High level overview

<ul>
    <li class="font-bold">
      <a href="/en/blog/docker-course-intro">
        Chapter 1: What exactly is a container (Basic network, namespaces, docker)?
      </a>
    </li>
    <li>
      <a href="/en/blog/what-is-a-container-image">
        Chapter 2: What exactly is an image (Building and working with images)?
      </a>
    </li>
    <li>
      <a href="/en/blog/what-exactly-is-a-volume">
        Chapter 3: What exactly is a volume (working with persistent data)?
      </a>
    </li>
    <li>
      <a href="/en/blog/docker-advanced-scenarios">
        Chapter 4: Advanced scenarios, Security, rootless containers and more.
      </a>
    </li>
</ul>

<br>

This page will only cover chapter 1.

<br>

#### **Try it yourself**
Drive the Docker daily-driver loop, run, ps, exec, stop, rm, in the guided terminal below.

<div id="ch-docker-basics" phx-hook="Challenge" phx-update="ignore" data-challenge="docker-basics" data-mode="scripted"></div>

<br>

#### **What is a container, really?**
A container is not magic, it is a few Linux primitives working together. These two labs run on a REAL Linux kernel (compiled to WebAssembly) right in your browser. First, isolate the filesystem with `chroot`:

<div id="ch-container-chroot" phx-hook="Challenge" phx-update="ignore" data-challenge="container-chroot" data-mode="v86"></div>

<br>

Then add process and hostname isolation with namespaces, and you have built a container by hand, exactly what Docker automates for you:

<div id="ch-container-namespaces" phx-hook="Challenge" phx-update="ignore" data-challenge="container-namespaces" data-mode="v86"></div>

<br>

Follow me on [LinkedIn](https://www.linkedin.com/in/gabrielgarrido/) and watch the video for free

<br>

---lang---
%{
  title: "Que es exactamente un contenedor?",
  author: "Gabriel Garrido",
  description: "En este curso pago vamos a ver docker en detalle, empezando por entender que es un contenedor.",
  tags: ~w(docker docker-course),
  published: false,
  image: "docker-logo.svg",
  sponsored: true,
  video: "AQpBRVMuR0NNLlYxa9rICtZPw9eAY88DExAv1hUQqI2TzLg9KTbLELcpnvGQfy6bbJuKd+eoVckZ3lN1SkSEJovTM3p+tFVP/cHbmEE=",
  encrypted_content: true,
  lang: "es"
}
---

### Introducción y agenda

Este curso te ayudará a entender y desmitificar Docker, para que tengas la confianza necesaria para usarlo y desplegarlo en cualquier proyecto.

#### Descripción general

<ul>
    <li class="font-bold">
      <a href="/es/blog/docker-course-intro">
        Capítulo 1: ¿Qué es exactamente un contenedor? (Redes, namespaces, docker)
      </a>
    </li>
    <li>
      <a href="/es/blog/what-is-a-container-image">
        Capítulo 2: ¿Qué es exactamente una imagen? (Creación y trabajo con imágenes)
      </a>
    </li>
    <li>
      <a href="/es/blog/what-exactly-is-a-volume">
        Capítulo 3: ¿Qué es exactamente un volumen? (Trabajo con datos persistentes)
      </a>
    </li>
    <li>
      <a href="/es/blog/docker-advanced-scenarios">
        Capítulo 4: Escenarios avanzados, Seguridad, contenedores rootless y mas
      </a>
    </li>
</ul>

Esta pagina solo cubre el capitulo 1.

<br>

Seguime en [LinkedIn](https://www.linkedin.com/in/gabrielgarrido/) para ver el video gratis

<br>
